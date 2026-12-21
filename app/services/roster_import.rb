# frozen_string_literal: true

require "csv"

# Reads a roster CSV (ours, or another platform's export), matches its rows to
# the unit's members and works out what an upload would change, so an admin can
# review it before anything is saved. Nothing here removes or deactivates a
# member: blanks are filled, other differences are only applied when ticked.
#
#   import = RosterImport.new(unit, csv_text, mapping: { 0 => "member_id", ... })
#   import.plans           # one RowPlan per data row
#   import.apply!(new_rows: [...], overwrite_rows: [...], links: [...])
#
# rubocop:disable Metrics/ClassLength
class RosterImport
  MAX_BYTES = 2.megabytes

  FIELDS = {
    "first_name" => "First name",
    "last_name" => "Last name",
    "full_name" => "Full name (Last, First)",
    "nickname" => "Nickname",
    "email" => "Email",
    "phone" => "Phone",
    "member_id" => "Member ID / BSA ID",
    "member_type" => "Adult or youth",
    "status" => "Status",
    "tags" => "Tags",
    "parent_ids" => "Parent IDs"
  }.freeze

  # Column headings we recognise, squeezed to lowercase letters and digits:
  # our own export's, and the usual ones in Scoutbook and TroopMaster exports.
  HEADINGS = {
    "member_id" => %w[memberid bsamemberid bsaid bsamembernumber bsanumber membernumber bsamemberno scoutplanid id],
    "first_name" => %w[firstname first givenname],
    "last_name" => %w[lastname last surname familyname],
    "full_name" => %w[name fullname membername],
    "nickname" => %w[nickname nick preferredname goesby],
    "email" => %w[email emailaddress email1 primaryemail homeemail],
    "phone" => %w[phone phonenumber homephone cellphone mobilephone mobile cell primaryphone phone1],
    "member_type" => %w[type membertype adultoryouth youthoradult adultyouth youthadult],
    "status" => %w[status memberstatus],
    "tags" => %w[tags tag patrol patrolname den denname],
    "parent_ids" => %w[parentids parentid parentmemberids parents]
  }.freeze

  TYPES = %w[youth adult].freeze
  STATUSES = %w[active registered inactive].freeze
  STATUS_LABELS = RosterExport::STATUS_LABELS

  # Fields compared with a matched member, in the order changes are listed
  COMPARED = %w[first_name last_name nickname email phone bsa_member_id member_type status tags].freeze
  FIELD_LABELS = {
    "first_name" => "first name", "last_name" => "last name", "nickname" => "nickname",
    "email" => "email", "phone" => "phone", "bsa_member_id" => "BSA ID", "member_type" => "type",
    "status" => "status", "tags" => "tags", "parent_ids" => "parent ID"
  }.freeze

  SCOUTPLAN_ID = /\ASP-?(\d+)\z/i

  class Error < StandardError; end

  # What the upload would do with one row of the file
  RowPlan = Struct.new(:line, :key, :name, :kind, :membership, :values, :fills, :overwrites,
    :warnings, :problem, :matched_by, :existing_user) do
    def new? = kind == :new
    def problem? = kind == :problem
    def overwrite? = kind == :overwrite
    def fill? = kind == :fill
    def unchanged? = kind == :unchanged
    def member_type = values["member_type"] || membership&.member_type
  end

  Change = Struct.new(:field, :from, :to) do
    def label = FIELD_LABELS[field]
  end

  LinkSuggestion = Struct.new(:child_key, :parent_key, :child_name, :parent_name, :reason, :note,
    :checked, :existing) do
    def value = "#{child_key}:#{parent_key}"
  end

  # Turn uploaded bytes into UTF-8 text. Spreadsheet programs on Windows still
  # save CSVs as Windows-1252, and Excel adds a byte-order mark to UTF-8 ones.
  def self.read_upload(bytes)
    raise Error, "Choose a CSV file to upload." if bytes.blank?
    raise Error, "That file is too large for a roster." if bytes.bytesize > MAX_BYTES

    text = bytes.dup.force_encoding(Encoding::UTF_8)
    text = bytes.dup.force_encoding(Encoding::Windows_1252).encode(Encoding::UTF_8) unless text.valid_encoding?
    text = text.delete_prefix("\uFEFF")
    new(nil, text).table # raises Error unless it parses
    text
  rescue Encoding::UndefinedConversionError
    raise Error, "That file isn't a CSV Scoutplan can read."
  end

  def self.squeeze(heading)
    heading.to_s.downcase.gsub(/[^a-z0-9]/, "")
  end

  def self.guess_type(value)
    case value.to_s.downcase.strip
    when /scouter|leader|adult|parent|guardian|committee|\Aa\z/ then "adult"
    when /youth|scout|cub|venturer|explorer|child|kid|\Ay\z/ then "youth"
    end
  end

  def self.guess_status(value)
    case value.to_s.downcase.strip
    when /inactive|former|dropped|expired|lapsed/ then "inactive"
    when /family|friend/ then "registered"
    when /active|current|registered|\Ayes\z/ then "active"
    end
  end

  attr_reader :unit, :mapping, :default_status, :type_values, :status_values

  def initialize(unit, csv_text, mapping: nil, default_status: "active", type_values: {}, status_values: {})
    @unit = unit
    @csv_text = csv_text
    @mapping = mapping&.to_h { |index, field| [index.to_i, field.presence] }
    @default_status = STATUSES.include?(default_status) ? default_status : "active"
    @type_values = type_values.to_h.transform_values(&:presence)
    @status_values = status_values.to_h.transform_values(&:presence)
  end

  #-------------------------------------------------------------------------
  # The file
  #-------------------------------------------------------------------------

  def table
    @table ||= begin
      rows = CSV.parse(@csv_text, skip_blanks: true).map { |row| row.map { |cell| cell.to_s.strip } }
      rows.reject! { |row| row.all?(&:blank?) }
      raise Error, "That file has no rows." if rows.empty?

      rows
    end
  rescue CSV::MalformedCSVError
    raise Error, "That file isn't a CSV Scoutplan can read."
  end

  def headers = table.first

  def data_rows = table.drop(1)

  # The columns as the Match columns step shows them
  def columns
    guesses = guessed_mapping
    headers.each_with_index.map do |header, index|
      samples = data_rows.map { |row| row[index].to_s }.reject(&:blank?).uniq.first(2)
      {index: index, header: header.presence || "Column #{index + 1}", samples: samples,
       field: mapping ? mapping[index] : guesses[index], recognized: guesses[index].present?}
    end
  end

  # One column per field, except tags, which can come from several (Patrol, Den)
  def guessed_mapping
    taken = Set.new
    headers.each_with_index.to_h do |header, index|
      field = HEADINGS.find { |_, names| names.include?(self.class.squeeze(header)) }&.first
      field = nil if field && field != "tags" && taken.include?(field)
      taken << field if field
      [index, field]
    end
  end

  def effective_mapping
    mapping || guessed_mapping
  end

  def mapping_errors
    fields = effective_mapping.values.compact
    errors = []
    duplicated = (fields - ["tags"]).tally.select { |_, count| count > 1 }.keys
    errors += duplicated.map { |field| "#{FIELDS[field]} is chosen for more than one column." }
    names = fields.include?("full_name") || (fields.include?("first_name") && fields.include?("last_name"))
    errors << "Choose the columns with first and last names." unless names
    errors
  end

  def distinct_values(field)
    indexes = effective_mapping.select { |_, mapped| mapped == field }.keys
    data_rows.flat_map { |row| indexes.map { |index| row[index] } }.compact_blank.uniq
  end

  # Each value the file uses for adult/youth or status, with what it means here
  def type_value_map
    distinct_values("member_type").to_h { |value| [value, type_values.fetch(value) { self.class.guess_type(value) }] }
  end

  def status_value_map
    distinct_values("status").to_h { |value| [value, status_values.fetch(value) { self.class.guess_status(value) }] }
  end

  #-------------------------------------------------------------------------
  # Review
  #-------------------------------------------------------------------------

  def plans
    @plans ||= build_plans
  end

  def plan_for(key)
    plans.find { |plan| plan.key == key }
  end

  def not_in_file
    matched = plans.filter_map { |plan| plan.membership&.id unless plan.new? }.to_set
    members.values.reject { |member| matched.include?(member.id) || member.status_inactive? }
      .sort_by { |member| [member.last_name.to_s, member.first_name.to_s] }
  end

  # Family links worth offering once the ticked new members exist. Links named
  # in the file come ticked; guesses from a shared last name or email do not.
  def link_suggestions(new_rows: [])
    people = linkable_people(new_rows.map(&:to_s))
    suggestions = {}

    plans.each do |plan|
      next unless people.key?(plan.key)

      Array(plan.values["parent_ids"]).each do |parent_id|
        parent_key = key_for_member_id(parent_id, people)
        add_suggestion(suggestions, people, plan.key, parent_key, "Parent ID in file", checked: true)
      end
    end

    @same_email.each do |child_key, parent_key, email|
      add_suggestion(suggestions, people, child_key, parent_key, "Same email", note: "Both use #{email}")
    end

    linked_children = suggestions.values.map(&:child_key).to_set
    people.each do |key, person|
      next unless key.start_with?("r") && person[:type] == "youth"
      next if linked_children.include?(key) || person[:membership]&.parents&.any?

      people.each do |parent_key, parent|
        next unless parent[:type] == "adult" && parent[:last_name].to_s.casecmp?(person[:last_name].to_s)

        add_suggestion(suggestions, people, key, parent_key, "Same last name")
      end
    end

    suggestions.values
  end

  def counts(new_rows: [], overwrite_rows: [])
    {
      new: plans.count { |plan| plan.new? && new_rows.include?(plan.key) },
      filled: plans.count { |plan| plan.fills.any? && plan.kind.in?(%i[fill overwrite]) },
      overwritten: overwrite_rows.count { |key| plan_for(key)&.overwrite? },
      overwrites: plans.count(&:overwrite?),
      skipped: plans.count(&:problem?)
    }
  end

  #-------------------------------------------------------------------------
  # Saving
  #-------------------------------------------------------------------------

  # Creates the ticked new members, fills blanks on matched ones, applies the
  # ticked overwrites and adds the ticked family links, all or nothing.
  def apply!(new_rows: [], overwrite_rows: [], links: [])
    new_rows = new_rows.map(&:to_s)
    overwrite_rows = overwrite_rows.map(&:to_s)
    created = {}
    result = Hash.new(0)

    ActiveRecord::Base.transaction do
      plans.each do |plan|
        case plan.kind
        when :new
          next unless new_rows.include?(plan.key)

          created[plan.key] = create_member(plan)
          result[:created] += 1
        when :fill, :overwrite
          overwrite = plan.overwrite? && overwrite_rows.include?(plan.key)
          next unless update_member(plan, overwrite: overwrite)

          result[:updated] += 1
        end
      end

      links.each do |value|
        child, parent = value.to_s.split(":").map { |key| resolve_key(key, created) }
        next unless child && parent && child != parent
        next if MemberRelationship.exists?(child_unit_membership: child, parent_unit_membership: parent)

        MemberRelationship.create!(child_unit_membership: child, parent_unit_membership: parent)
        result[:linked] += 1
      end
    end

    result
  end

  private

  def members
    @members ||= unit.memberships.includes(:user, :tags, :parents).index_by(&:id)
  end

  def members_by_bsa_id
    @members_by_bsa_id ||= members.values.select { |m| m.bsa_member_id.present? }
      .index_by { |m| m.bsa_member_id.downcase }
  end

  def members_by_email
    @members_by_email ||= members.values.reject(&:anonymous_email?).index_by { |m| m.email.downcase }
  end

  def member_for_id(member_id)
    return if member_id.blank?

    if (match = member_id.match(SCOUTPLAN_ID))
      members[match[1].to_i]
    else
      members_by_bsa_id[member_id.downcase]
    end
  end

  #--- reading rows -------------------------------------------------------

  def row_values(row)
    values = {}
    effective_mapping.each do |index, field|
      next if field.blank?

      cell = row[index].to_s.strip
      next if cell.blank?

      case field
      when "tags", "parent_ids"
        (values[field] ||= []).concat(cell.split(/[;,]/).map(&:strip).compact_blank)
      else
        values[field] = cell
      end
    end

    split_full_name(values)
    values["email"] = values["email"]&.downcase
    values["member_type"] = type_value_map[values["member_type"]] if values.key?("member_type")
    values["status"] = status_value_map[values["status"]] if values.key?("status")
    values["tags"] = values["tags"].uniq(&:downcase) if values["tags"]
    if values["member_id"].present? && !values["member_id"].match?(SCOUTPLAN_ID)
      values["bsa_member_id"] = values["member_id"]
    end
    values.compact_blank
  end

  def split_full_name(values)
    full = values.delete("full_name")
    return if full.blank?

    last, first = if full.include?(",")
      full.split(",", 2).map(&:strip)
    else
      full.split(/\s+/).then { |parts| [parts.pop, parts.join(" ")] }
    end
    values["first_name"] ||= first.presence
    values["last_name"] ||= last.presence
  end

  #--- planning -----------------------------------------------------------

  def build_plans
    @same_email = []
    claimed_members = {}
    claimed_emails = {}

    data_rows.each_with_index.map do |row, index|
      line = index + 2 # the heading is line 1
      values = row_values(row)
      plan = RowPlan.new(line: line, key: "r#{line}", values: values, fills: [], overwrites: [], warnings: [],
        name: [values["first_name"], values["last_name"]].compact.join(" "))

      match_member(plan)
      check_phone(plan)

      if plan.membership && (other = claimed_members[plan.membership.id])
        next problem(plan, "Same member as row #{other.line} (#{other.name}).")
      end

      check_email(plan, claimed_emails)
      next plan if plan.problem?

      claimed_members[plan.membership.id] = plan if plan.membership
      claimed_emails[values["email"]] = plan if values["email"]

      plan.membership ? compare(plan) : plan_new(plan)
      plan
    end
  end

  def problem(plan, message)
    plan.kind = :problem
    plan.problem = message
    plan
  end

  def match_member(plan)
    values = plan.values
    if (member = member_for_id(values["member_id"]))
      plan.membership = member
      plan.matched_by = :id
      return
    end

    member = values["email"] && members_by_email[values["email"]]
    return unless member && same_person?(member, values)

    plan.membership = member
    plan.matched_by = :email
  end

  # An email match only counts when the first names agree: Scoutbook often
  # lists a scout with a parent's address.
  def same_person?(member, values)
    file_names = values.values_at("first_name", "nickname").compact.map(&:downcase)
    member_names = [member.first_name, member.nickname].compact.map(&:downcase)
    file_names.intersect?(member_names)
  end

  def check_phone(plan)
    raw = plan.values["phone"]
    return unless raw

    normalized = PhonyRails.normalize_number(raw, default_country_code: "US")
    if normalized.present? && Phony.plausible?(normalized)
      plan.values["phone"] = normalized
    else
      plan.values.delete("phone")
      plan.warnings << "Phone #{raw} isn't a valid number, so it's left out."
    end
  end

  # Email addresses belong to one person across Scoutplan
  def check_email(plan, claimed)
    email = plan.values["email"]
    return unless email

    unless email.match?(URI::MailTo::EMAIL_REGEXP)
      plan.values.delete("email")
      plan.warnings << "Email #{email} isn't a valid address, so it's left out."
      return
    end

    if plan.membership && !plan.membership.email.casecmp?(email) &&
        User.where(email: email).where.not(id: plan.membership.user_id).exists? && !members_by_email[email]
      plan.values.delete("email")
      plan.warnings << "Email #{email} is used by another Scoutplan account, so it's left out."
      return
    end

    owner_plan = claimed[email]
    owner_member = members_by_email[email]
    owner_member = nil if owner_member == plan.membership
    return unless owner_plan || owner_member

    owner_key = owner_plan&.key || "m#{owner_member.id}"
    owner_name = owner_plan&.name || owner_member.full_name
    owner_type = owner_plan ? owner_plan.member_type : owner_member.member_type

    if plan.member_type == "youth" && owner_type == "adult"
      plan.values.delete("email")
      plan.warnings << "Email #{email} belongs to #{owner_name}, so it's left out."
      @same_email << [plan.key, owner_key, email]
    elsif owner_plan
      problem(plan, "Same email as row #{owner_plan.line} (#{owner_plan.name}).")
    else
      problem(plan, "Email #{email} belongs to #{owner_name}, who is already a member.")
    end
  end

  def plan_new(plan)
    values = plan.values
    return problem(plan, "No first or last name.") if values["first_name"].blank? || values["last_name"].blank?

    plan.kind = :new
    plan.existing_user = values["email"] && User.find_by(email: values["email"])
  end

  def compare(plan)
    member = plan.membership
    values = plan.values
    plan.name = member.full_name

    COMPARED.each do |field|
      next unless values.key?(field)

      (field == "tags") ? compare_tags(plan, values["tags"]) : compare_field(plan, field, values[field])
    end

    plan.kind = if plan.overwrites.any? then :overwrite
    elsif plan.fills.any? then :fill
    else :unchanged
    end
  end

  def current_value(member, field)
    case field
    when "email" then member.anonymous_email? ? nil : member.email
    when "member_type" then (member.member_type == "unknown") ? nil : member.member_type
    when "status" then member.status
    else member.user.public_send(field)
    end
  end

  def compare_field(plan, field, value)
    current = current_value(plan.membership, field)
    change = Change.new(field: field, from: current, to: value)

    if current.blank? then plan.fills << change
    elsif !current.to_s.casecmp?(value.to_s) then plan.overwrites << change
    end
  end

  # Tags only added count as filling a blank; dropping one is an overwrite
  def compare_tags(plan, tags)
    current = plan.membership.tags.map(&:name)
    missing = current.reject { |tag| tags.any? { |t| t.casecmp?(tag) } }
    added = tags.reject { |tag| current.any? { |t| t.casecmp?(tag) } }

    if missing.any? then plan.overwrites << Change.new(field: "tags", from: current, to: tags)
    elsif added.any? then plan.fills << Change.new(field: "tags", from: [], to: added)
    end
  end

  #--- family links -------------------------------------------------------

  def linkable_people(new_rows)
    people = members.values.reject(&:status_inactive?).to_h do |member|
      ["m#{member.id}", {name: member.full_name, type: member.member_type, last_name: member.last_name,
                         membership: member}]
    end

    plans.each do |plan|
      next if plan.problem? || (plan.new? && !new_rows.include?(plan.key))

      people.delete("m#{plan.membership.id}") if plan.membership
      people[plan.key] = {name: plan.name, type: plan.member_type, membership: plan.membership,
                           last_name: plan.values["last_name"] || plan.membership&.last_name}
    end
    people
  end

  def key_for_member_id(member_id, people)
    row = plans.find { |plan| plan.values["member_id"].to_s.casecmp?(member_id) && people.key?(plan.key) }
    return row.key if row

    member = member_for_id(member_id)
    return unless member

    plans.find { |plan| plan.membership == member && people.key?(plan.key) }&.key || "m#{member.id}"
  end

  def add_suggestion(suggestions, people, child_key, parent_key, reason, checked: false, note: nil)
    child = people[child_key]
    parent = people[parent_key]
    return unless child && parent && child_key != parent_key
    return if suggestions.key?([child_key, parent_key])

    existing = child[:membership] && parent[:membership] &&
      child[:membership].parents.include?(parent[:membership])
    suggestions[[child_key, parent_key]] = LinkSuggestion.new(
      child_key: child_key, parent_key: parent_key, child_name: child[:name], parent_name: parent[:name],
      reason: reason, checked: checked || existing, existing: existing,
      note: existing ? "Already linked; no change" : note
    )
  end

  #--- saving -------------------------------------------------------------

  def create_member(plan)
    values = plan.values
    user = plan.existing_user || User.new(
      first_name: values["first_name"], last_name: values["last_name"], nickname: values["nickname"],
      email: values["email"], phone: values["phone"], bsa_member_id: values["bsa_member_id"]
    )
    membership = unit.memberships.new(user: user, role: :member,
      status: values["status"] || default_status,
      member_type: values["member_type"] || :unknown)
    membership.tag_list = values["tags"] if values["tags"]
    membership.save!
    membership
  end

  def update_member(plan, overwrite:)
    changes = plan.fills + (overwrite ? plan.overwrites : [])
    return false if changes.empty?

    member = plan.membership
    changes.each do |change|
      case change.field
      when "member_type", "status" then member.public_send(:"#{change.field}=", change.to)
      when "tags" then member.tag_list = tags_after(member, change)
      else member.user.public_send(:"#{change.field}=", change.to)
      end
    end
    member.user.save! if member.user.changed?
    member.save!
    true
  end

  # A fill adds the file's new tags; an overwrite makes them match the file
  def tags_after(member, change)
    change.from.empty? ? member.tags.map(&:name) + change.to : change.to
  end

  def resolve_key(key, created)
    case key
    when /\Am(\d+)\z/ then members[Regexp.last_match(1).to_i]
    when /\Ar\d+\z/
      created[key] || plan_for(key)&.then { |plan| plan.membership unless plan.new? }
    end
  end
end
# rubocop:enable Metrics/ClassLength
