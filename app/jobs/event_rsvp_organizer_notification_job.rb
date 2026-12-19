# Retired (#66): nothing enqueues this any more. The class stays so runs queued before the
# change finish quietly rather than fail on a missing job class.
class EventRsvpOrganizerNotificationJob < ApplicationJob
  queue_as :default

  def perform(*)
  end
end
