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

  def enqueue_confirmation
    EventRsvpConfirmation.with(record: self, event_rsvp: self).deliver_later(confirmation_recipients)
  end
end
