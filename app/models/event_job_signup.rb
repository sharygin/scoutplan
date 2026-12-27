# A member on one of an event's jobs (#4): volunteered until an organizer confirms them, or
# confirmed at once when an organizer assigns them. Only someone going to the event can be on
# a job; saying Regrets (or the RSVP going away) takes them off.
class EventJobSignup < ApplicationRecord
  belongs_to :event_job
  belongs_to :unit_membership
  belongs_to :confirmed_by, class_name: "UnitMembership", optional: true

  has_one :event, through: :event_job

  validates :unit_membership_id, uniqueness: {scope: :event_job_id}
  validate :member_is_going, on: :create

  after_commit :notify_confirmed, if: :just_confirmed?

  # Set by an organizer who confirms someone and chooses not to tell them (#29)
  attr_accessor :confirmation_declined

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

  # Being confirmed is news to the member, unless they did it themselves
  def tells_member?
    confirmed? && confirmed_by.user != unit_membership.user
  end

  private

  def member_is_going
    rsvp = event_job&.event&.rsvps&.find_by(unit_membership_id: unit_membership_id)
    errors.add(:unit_membership, "must be going to the event") unless rsvp&.going?
  end

  def just_confirmed?
    saved_change_to_confirmed_at? && confirmed? && confirmed_by.present?
  end

  def notify_confirmed
    return if confirmation_declined || !tells_member?

    EventJobConfirmationNotifier.with(event_job_signup: self).deliver_later(unit_membership)
  end
end
