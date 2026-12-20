# frozen_string_literal: true

require "rails_helper"

# The event form sends the time slots' name it shows; it used to always send "shifts" (#69)
describe "the time slots' name on the event form", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:event) { FactoryBot.create(:event, :published, unit: unit, shift_name: "Shifts at the booth") }

  before do
    event.event_shifts.create!(name: "9–12")
    login_as(admin.user, scope: :user)
  end

  it "sends the saved name back unchanged" do
    get edit_unit_event_path(unit, event)
    field = Nokogiri::HTML(response.body).at_css("input[type=hidden][name='event[shift_name]']")

    expect(field["value"]).to eq("Shifts at the booth")
    expect(field["data-event-shift-target"]).to eq("eventShiftName")
  end

  it "asks for names in a dialog, not window.prompt" do
    get edit_unit_event_path(unit, event)

    expect(Nokogiri::HTML(response.body).at_css("dialog[data-event-shift-target=dialog] input#event_shift_dialog_input")).to be_present
  end
end
