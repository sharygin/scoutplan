# frozen_string_literal: true

require "rails_helper"

describe "RSVP dates on the event form", type: :feature, js: true do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: admin.unit, rsvp_opens_at: Date.current,
      starts_at: 20.days.from_now, ends_at: 20.days.from_now + 1.hour, rsvp_closes_at: closes_on)
  end

  before do
    login_as(admin.user, scope: :user)
    visit edit_unit_event_path(admin.unit, event)
    expect(page).to have_css("#event_title:focus") # the form's script has started
  end

  def start_on(date)
    page.execute_script(<<~JS, date.to_s)
      const field = document.querySelector("#event_starts_at_date")
      field.value = arguments[0]
      field.dispatchEvent(new Event("change", { bubbles: true }))
    JS
  end

  def closes_at
    find("#event_rsvp_closes_at", visible: :all).value.to_date
  end

  context "when RSVPs close on the first day" do
    let(:closes_on) { 20.days.from_now.to_date }

    it "keeps them closing on the first day when the event moves" do
      start_on(30.days.from_now.to_date)
      expect(closes_at).to eq(30.days.from_now.to_date)

      start_on(10.days.from_now.to_date)
      expect(closes_at).to eq(10.days.from_now.to_date)
    end
  end

  context "when RSVPs close earlier" do
    let(:closes_on) { 15.days.from_now.to_date }

    it "leaves the closing date unless the event would start before it" do
      start_on(30.days.from_now.to_date)
      expect(closes_at).to eq(15.days.from_now.to_date)

      start_on(10.days.from_now.to_date)
      expect(closes_at).to eq(10.days.from_now.to_date)
    end
  end
end

describe "RSVP dates on a new event", type: :feature do
  it "open today and close on the first day" do
    admin = FactoryBot.create(:member, :admin)
    login_as(admin.user, scope: :user)
    visit new_unit_event_path(admin.unit)

    expect(find("#event_rsvp_opens_at", visible: :all).value).to eq(Date.current.to_s)
    expect(find("#event_rsvp_closes_at", visible: :all).value).to eq(find("#event_starts_at_date", visible: :all).value)
  end
end
