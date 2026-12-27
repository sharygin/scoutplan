# rubocop:disable Metrics/ClassLength
class Unit < ApplicationRecord
  BUSINESS_HOURS = [9, 18].freeze

  # Choices for how many days ahead the Weekly Digest covers, and the most events it lists
  # (0 means no limit).
  DIGEST_HORIZON_DAYS = [7, 14, 30, 45, 60].freeze
  DIGEST_MAX_EVENTS = [0, 5, 10, 15, 20, 30].freeze

  include DistributionLists
  include Seasons

  has_one :payment_account

  has_many :documents, as: :documentable
  has_many :unit_tags, dependent: :destroy
  has_many :events
  has_many :event_categories
  has_many :external_integrations, dependent: :destroy
  has_many :unit_memberships
  has_many :users, through: :unit_memberships
  has_many :locations, through: :events
  has_many :news_items
  has_many :tasks, as: :taskable
  has_many :locations
  has_many :messages, through: :unit_memberships
  has_many :packing_lists, dependent: :destroy
  has_many :photos, dependent: :destroy
  has_many :payments, through: :events
  has_many :wiki_pages

  has_one_attached :logo

  # Set by the Unit Profile form's "Remove logo" button; removes the logo once the unit saves.
  attribute :remove_logo, :boolean, default: false
  before_save :discard_new_logo, if: :remove_logo
  after_save :purge_logo, if: :remove_logo

  # Optional admin-written note shown at the top of the next Weekly Digest. Cleared after the
  # digest sends unless settings(:communication).digest_note_keep is "true".
  has_rich_text :digest_note

  validates_presence_of :name
  validates_presence_of :location
  validates_presence_of :slug
  validates_uniqueness_of :email
  validates_uniqueness_of :slug

  alias_method :memberships, :unit_memberships
  alias_method :members, :unit_memberships
  alias_method :categories, :event_categories

  after_create :populate_categories
  before_validation :generate_slug

  enum :status, {active: "active", inactive: "inactive"}

  delegate :transaction_fees_covered_by, to: :payment_account

  has_settings class_name: "UnitSettings" do |s|
    s.key :appearance, defaults: {main_color: "#003F87"}
    s.key :communication, defaults: {config_timestamp: nil, digest: true, rsvp_nag: "true", rsvp_last_call: "true", rsvp_confirmation: "false",
                                     event_reminders: true,
                                     digest_note_keep: "false",
                                     digest_day_of_week: SendWeeklyDigestJob::DEFAULT_DAY_OF_WEEK,
                                     digest_hour_of_day: SendWeeklyDigestJob::DEFAULT_HOUR_OF_DAY,
                                     digest_horizon_days: DIGEST_HORIZON_DAYS.first,
                                     digest_max_events: 0,
                                     rsvp_nag_day_of_week: RsvpNagJob::DEFAULT_DAY_OF_WEEK,
                                     rsvp_nag_hour_of_day: RsvpNagJob::DEFAULT_HOUR_OF_DAY}
    s.key :locale, defaults: {time_zone: "Eastern Time (US & Canada)",
                              meeting_location: nil, meeting_address: nil}
    s.key :utilities, defaults: {fire_scheduled_tasks: false}
    s.key :documents, defaults: {home_layout: "[]"}
    s.key :permissions, defaults: {event_organizers_send_messages: "false", members_send_messages: "false",
                                   youth_send_messages: "false", members_see_rsvp_summary: "false"}
    s.key :medical_forms, defaults: {rsvp_acknowledgement: "true", acknowledgement_text: ""}
    s.key :calendar, defaults: {name: "", show_prefix: "true", prefix: "", reminder: "1h"}
  end

  # Unit Settings → Policies: who besides admins may send messages (see MessagePolicy#sender?)
  # Whether RSVPs to events needing medical form C ask for an acknowledgement (#10).
  def medical_forms_acknowledgement?
    settings(:medical_forms).rsvp_acknowledgement.to_s == "true"
  end

  # The acknowledgement's wording after the bold "MED FORMS ... are required.": the unit's own,
  # or the default when left blank.
  def medical_forms_acknowledgement_text
    settings(:medical_forms).acknowledgement_text.presence || I18n.t("medical_forms_acknowledgement.default_text")
  end

  def event_organizers_send_messages?
    settings(:permissions).event_organizers_send_messages.to_s == "true"
  end

  def members_send_messages?
    settings(:permissions).members_send_messages.to_s == "true"
  end

  def youth_send_messages?
    settings(:permissions).youth_send_messages.to_s == "true"
  end

  # Whether every member sees the RSVP counts on the event page, or only organizers
  # (see EventDashboardPolicy#summary?)
  def members_see_rsvp_summary?
    settings(:permissions).members_see_rsvp_summary.to_s == "true"
  end

  # Unit Settings → Calendar: how events appear in the calendars people subscribe to. A blank name
  # or prefix follows the unit's name.
  def calendar_name
    settings(:calendar).name.presence || name
  end

  def calendar_prefix
    settings(:calendar).prefix.presence || short_name if calendar_prefix?
  end

  def calendar_prefix?
    settings(:calendar).show_prefix.to_s == "true"
  end

  # Rendered HTML of the digest note, or nil when there isn't one. The digest job snapshots this
  # into the notifier params so every queued email renders the same note, even after it's cleared.
  def digest_note_html
    digest_note.present? ? digest_note.to_s : nil
  end

  # HTML for a preview or test send. With +draft+ (unsaved editor contents, possibly blank) it
  # renders that instead of the saved note, sanitized the same way Action Text renders it.
  def digest_note_preview_html(draft = nil)
    return digest_note_html if draft.nil?

    note = ActionText::RichText.new(body: draft)
    note.present? ? note.to_s : nil
  end

  # How far ahead the Weekly Digest looks, in days, counting today. Upstream's digest covered
  # seven days, so that stays the default.
  def digest_horizon_days
    days = settings(:communication).digest_horizon_days.to_i
    days.between?(1, DIGEST_HORIZON_DAYS.last) ? days : DIGEST_HORIZON_DAYS.first
  end

  # The most events the digest lists, or nil for no limit.
  def digest_max_events
    max = settings(:communication).digest_max_events.to_i
    max.positive? ? max : nil
  end

  # Published events for the digest: from now through the end of the horizon's last day in the
  # unit's time zone, soonest first, capped at digest_max_events.
  def digest_events
    scope = events.published.where(starts_at: Time.current..digest_horizon_end)
    digest_max_events ? scope.limit(digest_max_events) : scope
  end

  # The events whose digest cards show RSVP counts for +member+: those they organize, or every
  # event if their "Show RSVP counts for all events" switch is on. Only events that take RSVPs, haven't
  # started and fall within the digest's horizon, and only those the member may see.
  def digest_rsvp_event_ids_for(member)
    scope = events.published.where(requires_rsvp: true, starts_at: Time.current..digest_horizon_end)
    unless member.settings(:communication).receives_all_rsvps.to_s == "true"
      scope = scope.where(id: EventOrganizer.where(unit_membership: member).select(:event_id))
    end
    scope.select { |event| EventPolicy.new(member, event).show? }.map(&:id).to_set
  end

  def digest_horizon_end
    Time.use_zone(time_zone) { (digest_horizon_days - 1).days.from_now.end_of_day }
  end

  # Whether to remind those who haven't answered just before an event's RSVPs close (#75)
  def rsvp_last_calls?
    settings(:communication).rsvp_last_call.to_s == "true"
  end

  # Whether every RSVP is confirmed to the participant (#92). Approvals are sent either way.
  def rsvp_confirmations?
    settings(:communication).rsvp_confirmation.to_s == "true"
  end

  def keep_digest_note?
    settings(:communication).digest_note_keep.to_s == "true"
  end

  # Clears the note only if it hasn't been edited since +sent_version+ (its updated_at at send
  # time), so an admin's edit made while the digest was going out isn't thrown away.
  def clear_digest_note!(sent_version:)
    note = reload_rich_text_digest_note
    return if note.nil? || note.updated_at != sent_version

    note.destroy!
    reload_rich_text_digest_note
  end

  def attachments
    ActiveStorage::Attachment.includes(:blob)
      .with_all_variant_records
      .where(record_type: "Event", record_id: events.collect(&:id))
  end

  def self.current
    @@current_unit
  end

  def self.current=(unit)
    @@current_unit = unit
  end

  def self.find_by_slug(slug)
    find_by(slug: slug)
  end

  def self.find_by_slug!(slug)
    find_by!(slug: slug)
  end

  def self.find_by_id_or_slug(id_or_slug)
    find_by(id: id_or_slug) || find_by(slug: id_or_slug)
  end

  def from_address
    "#{slug}@#{ENV.fetch("EMAIL_DOMAIN")}"
  end

  def messages
    # members.collect(&:messages)
    Message.where(author_id: members.collect(&:id))
  end

  def membership_for(user)
    members.includes(:parent_relationships, :child_relationships).find_by(user: user)
  end

  def name_and_location
    "#{name} #{location}"
  end

  def next_event
    @next_event ||= events.future.published.order(:starts_at).first
  end

  def payments_enabled?
    payment_account.present? && payment_account.active?
  end

  def planner
    Planner.new(self)
  end

  def default_event_category
    categories.first
  end

  def short_name
    name.split.map { |word| word.numeric? ? word : word.first }.join
  end

  def time_zone
    settings(:locale).time_zone
  end

  # given a datetime, returns the nearest datetime that is within business hours
  def in_business_hours(datetime)
    dt = datetime.in_time_zone(time_zone)
    if dt.hour < BUSINESS_HOURS.first
      dt.change(hour: BUSINESS_HOURS.first, min: 0, sec: 0).utc
    elsif dt.hour >= BUSINESS_HOURS.last
      dt.change(hour: BUSINESS_HOURS.last, min: 0, sec: 0).utc
    else
      datetime
    end
  end

  def datetime_in_business_hours(datetime)
    in_business_hours(datetime)
  end

  def to_s
    name
  end

  # acts like .update, but for settings as defined at the top of the class
  def update_settings(params)
    params.each do |key, value|
      settings(key.to_sym).update!(value)
    end
  end

  private

  # Remove submits the whole form, along with any new logo that was chosen but not saved.
  def discard_new_logo
    attachment_changes.delete("logo")
  end

  def purge_logo
    self.remove_logo = false
    logo.purge_later
  end

  # TODO: move this somewhere else
  def populate_categories
    EventCategory.seeds.each do |category|
      event_categories.create(
        name: category.name,
        glyph: category.glyph,
        color: category.color
      )
    end
  end

  def generate_slug
    return if slug.present? || name.blank?

    candidate = base = name.parameterize
    candidate = base + "-#{SecureRandom.hex(6)}" while Unit.where(slug: candidate).exists?

    update(slug: candidate)
  end
end
# rubocop:enable Metrics/ClassLength
