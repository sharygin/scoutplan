class EventRsvp < ApplicationRecord
  RESPONSE_OPTIONS = { accepted: 1, accepted_pending: 3, declined: 0, declined_pending: 2 }.freeze

  include Notifiable

  # Who changed an RSVP or attendance record and when, shown to organizers on the event dashboard
  has_paper_trail ignore: [:updated_at]

  # Deliberately not `touch: true`. That moved events.updated_at, which EventReminderJob,
  # RsvpLastCallJob and OrganizerPrepJob all read as a staleness guard -- so every RSVP scheduled a
  # duplicate reminder that later bailed, and every RSVP took a write on the shared event row.
  # #record_rsvp_activity below carries the same signal for cache keys instead.
  belongs_to :event
  belongs_to :unit_membership
  belongs_to :member, class_name: "UnitMembership", foreign_key: "unit_membership_id"
  belongs_to :respondent, class_name: "UnitMembership"

  before_save :enforce_approval_policy
  after_commit :record_rsvp_activity
  after_save :leave_event_jobs, unless: :going?
  after_save :leave_jobs_in_other_shifts, if: -> { going? && saved_change_to_event_shift_ids? }
  after_destroy :leave_event_jobs

  has_many :documents, as: :documentable, dependent: :destroy
  has_one :unit, through: :unit_membership
  has_one :user, through: :unit_membership
  validates_uniqueness_of :event, scope: :unit_membership
  validates :response, presence: { message: "requires a response" }
  validate :common_unit?
  validate :response_allowed?

  enum :response, RESPONSE_OPTIONS

  delegate :reply_to, to: :event
  delegate :organizers?, to: :event
  delegate_missing_to :unit_membership

  scope :ordered, -> { includes(unit_membership: :user).order("users.last_name, users.first_name") }
  scope :youth, -> { joins(:unit_membership).merge(UnitMembership.youth) }
  scope :adult, -> { joins(:unit_membership).merge(UnitMembership.adult) }
  scope :accepted_intent, -> { where(response: %w[accepted accepted_pending]) }
  scope :declined_intent, -> { where(response: %w[declined declined_pending]) }
  scope :recent, -> { where("event_rsvps.updated_at > ?", 24.hours.ago) }

  # Stamps the event so anything caching RSVP-derived output (the agenda dashboard tiles) can key
  # on it. update_column skips callbacks and does not move updated_at, so this does not re-enqueue
  # the reminder jobs the way `touch: true` did.
  def record_rsvp_activity
    return if destroyed_by_association # the event itself is going away
    return unless event&.persisted?

    event.update_column(:rsvps_updated_at, Time.current)
  end

  # Every recorded change to an event's RSVPs, newest first, including ones since cleared
  def self.history_for(event)
    PaperTrail::Version.where(item_type: name)
      .where("COALESCE(object->>'event_id', object_changes->'event_id'->>1) = ?", event.id.to_s)
      .order(id: :desc)
  end

  ### validations
  def common_unit?
    errors.add(:event, "and Member must belong to the same Unit") unless event.unit == unit_membership.unit
  end

  def response_allowed?
    return true if EventRsvpPolicy.new(respondent, self).create?

    errors.add(:event_rsvp, "respondent is not authorized to create or edit this RSVP")
  end

  def document?(document_type)
    documents.find_by(document_type: document_type)
  end

  def documents_received?
    (event.document_types.required - documents.collect(&:document_type)).blank?
  end

  def done?
    return true unless response == "accepted"
    return false if event.requires_payment? && !paid
    return false if event.documents_required? && !documents_received?

    true
  end

  def action_pending?
    !done?
  end

  # The column allows null, which means the same as none
  def event_shift_ids
    super || []
  end

  ### payment methods
  def cost
    return 0 unless accepted? || accepted_pending?

    adult? ? event.cost_adult : event.cost_youth
  end

  def payments
    event.payments.where(unit_membership: unit_membership)
  end

  def balance_due
    cost - amount_paid
  end

  def amount_paid
    payments.sum(&:amount_in_dollars)
  end

  def paid_in_full?
    balance_due.zero?
  end

  def payment_status
    return :in_full if balance_due.zero?
    return :partial if amount_paid.positive?

    :none
  end

  ### approval methods
  def enforce_approval_policy
    return unless requires_approval?

    self.response = case response
                    when "accepted" then "accepted_pending"
                    when "declined" then "declined_pending"
                    else response
                    end
    self.approved = pending_approval?(response_was) && !pending_approval?
  end

  def self_responded?
    respondent == member
  end

  def approvers
    member.parents
  end

  def requires_approval?
    respondent.youth?
  end

  def pending_approval?(val = nil)
    %w[declined_pending accepted_pending].include?(val || response)
  end

  def recent?
    updated_at > 1.day.ago
  end

  def going?
    accepted? || accepted_pending?
  end

  # Only someone going can be on one of the event's jobs (#4).
  def leave_event_jobs
    event_job_signups.destroy_all
  end

  # Nor can anyone do a job in a time slot they aren't there for (#101).
  def leave_jobs_in_other_shifts
    event_job_signups.where.not(event_jobs: {event_shift_id: nil}).where.not(event_jobs: {event_shift_id: event_shift_ids}).destroy_all
  end

  def event_job_signups
    EventJobSignup.joins(:event_job).where(unit_membership_id: unit_membership_id, event_jobs: {event_id: event_id})
  end
end
