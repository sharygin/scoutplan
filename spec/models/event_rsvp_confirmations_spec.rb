# frozen_string_literal: true

require "rails_helper"

# Whether RSVPs are confirmed is the unit's choice, off to start with (#92)
RSpec.describe "RSVP confirmations", type: :model do
  include ActiveJob::TestHelper

  let(:unit) { FactoryBot.create(:unit, allow_youth_rsvps: true) }
  let(:event) { FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, allow_youth_rsvps: true) }
  let(:parent) { FactoryBot.create(:member, unit: unit) }
  let(:youth) { FactoryBot.create(:member, :youth_with_rsvps, unit: unit) }

  before { youth.parent_relationships.create!(parent_unit_membership: parent) }

  def confirmations
    Noticed::Event.where(type: "EventRsvpConfirmation").count
  end

  def answer(member, respondent, response = "accepted")
    perform_enqueued_jobs(only: Noticed::EventJob) { event.rsvps.create!(unit_membership: member, respondent: respondent, response: response) }
  end

  it "are off unless the unit asks for them" do
    expect { answer(parent, parent) }.not_to change { confirmations }

    unit.settings(:communication).update!(rsvp_confirmation: "true")
    expect { answer(youth, parent) }.to change { confirmations }.by(1)
  end

  it "still ask parents to approve a youth's RSVP, and tell the youth once they have" do
    rsvp = nil
    expect { rsvp = answer(youth, youth) }.to change { confirmations }.by(1)
    expect(rsvp).to be_accepted_pending

    expect { perform_enqueued_jobs(only: Noticed::EventJob) { rsvp.update!(respondent: parent, response: "accepted") } }.to change { confirmations }.by(1)
  end
end
