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

  it "has no switch: the options are the setting" do
    get edit_unit_event_path(unit, event)
    html = Nokogiri::HTML(response.body)

    expect(html.at_css("#time_shifts")).to be_nil
    expect(html.at_css("h4[data-event-shift-target=heading]").text).to eq("Shifts at the booth")
    expect(html.css("#existing_event_shifts .event-shift-display-name").map(&:text).map(&:strip)).to eq(["9–12"])
    expect(html.at_css("dialog[data-event-shift-target=dialog]")["class"]).to include("m-auto")
  end

  it "turns time slots off when the last option is removed" do
    shift = event.event_shifts.first
    patch unit_event_path(unit, event), params: {event: {event_shifts_attributes: {
      "0" => {id: shift.id, name: shift.name, _destroy: "1"}
    }}}

    expect(event.reload).not_to be_shifts
  end
end
