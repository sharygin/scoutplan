require "rails_helper"

RSpec.describe EventRsvpOrganizerNotificationJob, type: :job do
  it "sends nothing for a run queued before it was retired" do
    event = FactoryBot.create(:event)

    expect { described_class.perform_now(event) }.not_to have_enqueued_job
  end
end
