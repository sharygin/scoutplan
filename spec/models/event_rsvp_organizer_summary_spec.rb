# frozen_string_literal: true

require "rails_helper"

# #66: organizers follow RSVPs in the weekly digest and on the dashboard, not a 7pm email
describe EventRsvp do
  include ActiveJob::TestHelper

  it "no longer schedules the organizer summary" do
    event = FactoryBot.create(:event, :published, :requires_rsvp)
    member = FactoryBot.create(:member, unit: event.unit)

    expect { event.rsvps.create!(unit_membership: member, response: "accepted", respondent: member) }
      .not_to have_enqueued_job(EventRsvpOrganizerNotificationJob)
  end
end
