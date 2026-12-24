# frozen_string_literal: true

require "rails_helper"

RSpec.describe RsvpRemindersHelper, type: :helper do
  let(:unit) { FactoryBot.create(:unit) }

  it "gives the day and time of the unit's weekly prompt" do
    unit.settings(:communication).update!(rsvp_nag: "true", rsvp_nag_day_of_week: "thursday", rsvp_nag_hour_of_day: "17")

    expect(helper.rsvp_reminders_hint(unit)).to include("every Thursday at 5 PM", "last call")
  end

  it "mentions only the last call when the weekly prompt is off" do
    unit.settings(:communication).update!(rsvp_nag: "false")

    expect(helper.rsvp_reminders_hint(unit)).to include("last call")
    expect(helper.rsvp_reminders_hint(unit)).not_to include("prompted")
  end
end
