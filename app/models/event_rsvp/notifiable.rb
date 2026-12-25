module EventRsvp::Notifiable
  extend ActiveSupport::Concern

  # Organizers used to get a 7pm email when RSVPs arrived; it went out only after a 24-hour lull,
  # so a steady trickle was never reported (#66). They now see a table of their events' RSVPs in
  # the weekly digest, and the event dashboard any time.
  included do
    after_save_commit :enqueue_confirmation
  end

  private

  def confirmation_recipients
    return unit_membership.family if requires_approval? # <- code smell

    [unit_membership]
  end

  # Once the event has started these records are attendance, corrected by an organizer; nobody
  # needs an RSVP confirmation for that.
  def enqueue_confirmation
    return if event.started? || !confirmation_needed?

    EventRsvpConfirmation.with(record: self, event_rsvp: self).deliver_later(confirmation_recipients)
  end

  # Each event chooses whether its RSVPs are confirmed (#75). A youth's RSVP always goes to the
  # parents to approve, and the youth always hears once it is approved.
  def confirmation_needed?
    event.rsvp_confirmations? || requires_approval? || just_approved?
  end

  def just_approved?
    response_previously_was.to_s.end_with?("_pending") && !pending_approval?
  end
end
