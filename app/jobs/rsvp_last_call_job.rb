class RsvpLastCallJob < ApplicationJob
  queue_as :default

  attr_reader :event

  # See EventReminderJob: the trailing argument is tolerated for jobs queued under the old
  # scheme and ignored. Idempotency comes from the Noticed check below, which is state-based
  # and cannot be broken by an unrelated touch the way comparing updated_at could.
  def perform(event_id, _legacy_timestamp = nil)
    @event = Event.find(event_id)
    return if @event.notifications.where(type: "RsvpLastCallNotifier::Notification").count.positive?
    return unless should_run?

    RsvpLastCallNotifier.with(record: event, event: event).deliver_later(recipients)
  end

  private

  # Everyone asked who hasn't answered, and the parents of any youth among them, once each. The email
  # names who in the family is missing.
  def recipients
    unanswered = event.non_respondents.to_a
    (unanswered + unanswered.select(&:youth?).flat_map(&:parents).reject(&:status_inactive?)).uniq
  end

  def should_run?
    event.unit.rsvp_last_calls? && event.rsvp_open?
  end
end
