# A member on one of an event's jobs (#4): volunteered until an organizer confirms them, or
# confirmed at once when an organizer assigns them. Only someone going to the event, and to the
# job's time slot if it has one, can be on a job; no longer going takes them off.
class EventJobSignup < ApplicationRecord
  belongs_to :event_job
  belongs_to :unit_membership
  belongs_to :confirmed_by, class_name: "UnitMembership", optional: true

  has_one :event, through: :event_job

  validates :unit_membership_id, uniqueness: {scope: :event_job_id}
  validate :member_is_going, on: :create

  scope :confirmed, -> { where.not(confirmed_at: nil) }
  scope :volunteered, -> { where(confirmed_at: nil) }

  def confirmed?
    confirmed_at.present?
  end

  def confirm!(by)
    update!(confirmed_at: Time.current, confirmed_by: by)
  end

  def unconfirm!
    update!(confirmed_at: nil, confirmed_by: nil)
  end

  private

  def member_is_going
    rsvp = event_job&.event&.rsvps&.find_by(unit_membership_id: unit_membership_id)
    errors.add(:unit_membership, "must be going to the event") unless rsvp && event_job.during?(rsvp)
  end
end
