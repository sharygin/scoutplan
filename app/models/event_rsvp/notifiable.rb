module EventRsvp::Notifiable
  extend ActiveSupport::Concern

  # Organizers used to get a 7pm email when RSVPs arrived; it went out only after a 24-hour lull,
  # so a steady trickle was never reported (#66). They now see a table of their events' RSVPs in
  # the weekly digest, and the event dashboard any time.
  included do
    after_save_commit :enqueue_confirmation

    # Set by an organizer who changes an answer and chooses not to send a confirmation (#29).
    # Parents are asked to approve all the same.
    attr_accessor :confirmation_declined
  end

  # Who is told about the answer just saved. Once the event has started these records are
  # attendance, corrected by an organizer; nobody needs an RSVP confirmation for that.
  def confirmation_recipients
    return [] if event.started? || !confirmation_needed?
    return unit_membership.family if requires_approval? # <- code smell

    [unit_membership]
  end

  private

  def enqueue_confirmation
    return if confirmation_declined && !requires_approval?

    recipients = confirmation_recipients
    EventRsvpConfirmation.with(record: self, event_rsvp: self).deliver_later(recipients) if recipients.any?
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
