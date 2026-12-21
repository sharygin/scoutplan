# frozen_string_literal: true

require "csv"

# The unit's roster as a CSV an admin can edit in a spreadsheet and upload
# again through RosterImport. Every member is included, inactive ones too.
class RosterExport
  HEADERS = ["Member ID", "First name", "Last name", "Nickname", "Email", "Phone",
    "Type", "Status", "Tags", "Parent IDs"].freeze

  STATUS_LABELS = {"active" => "Active", "registered" => "Family & Friends", "inactive" => "Inactive"}.freeze

  # The BSA ID when the member has one, otherwise a Scoutplan ID derived from
  # the membership, so every row can be matched again on upload.
  def self.member_id(membership)
    membership.user.bsa_member_id.presence || "SP-#{membership.id}"
  end

  # US numbers read best as (503) 555-0101; others keep their country code
  def self.display_phone(phone)
    return "" if phone.blank?

    digits = Phony.normalize(phone)
    Phony.format(digits, format: digits.start_with?("1") ? :national : :international)
  rescue Phony::NormalizationError, ArgumentError
    phone
  end

  def initialize(unit)
    @unit = unit
  end

  def filename
    "#{@unit.name.parameterize}-roster-#{Date.current.iso8601}.csv"
  end

  def to_csv
    CSV.generate do |csv|
      csv << HEADERS
      memberships.each { |membership| csv << row(membership).map(&:presence) }
    end
  end

  # The first few rows, to show what the download looks like
  def preview_rows(limit = 3)
    memberships.limit(limit).map { |membership| row(membership) }
  end

  private

  def memberships
    @unit.memberships
      .includes(:user, :tags, parents: :user)
      .joins(:user)
      .order("users.last_name, users.first_name")
  end

  def row(membership)
    user = membership.user
    [
      self.class.member_id(membership),
      user.first_name,
      user.last_name,
      user.nickname,
      user.display_email,
      self.class.display_phone(user.phone),
      (membership.member_type == "unknown") ? "" : membership.member_type,
      STATUS_LABELS[membership.status],
      membership.tags.map(&:name).sort.join("; "),
      membership.parents.map { |parent| self.class.member_id(parent) }.join("; ")
    ]
  end
end
