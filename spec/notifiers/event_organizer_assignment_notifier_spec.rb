# frozen_string_literal: true

require "rails_helper"

RSpec.describe EventOrganizerAssignmentNotifier do
  include ActiveJob::TestHelper

  let!(:event) { FactoryBot.create(:event, :published) }
  let!(:organizer) { FactoryBot.create(:member, unit: event.unit) }
  let!(:assigner) { FactoryBot.create(:member, unit: event.unit) }

  before { Flipper.enable(:deliver_email) }

  def assign
    clear_enqueued_jobs
    event.event_organizers.create!(unit_membership: organizer, assigned_by: assigner)
    3.times { perform_enqueued_jobs }
  end

  it "emails the new organizer" do
    expect { assign }.to change { ActionMailer::Base.deliveries.count }.by(1)
  end

  it "respects a member who has turned email off" do
    organizer.settings(:communication).update!(via_email: "false")

    expect { assign }.not_to change { ActionMailer::Base.deliveries.count }
  end
end
