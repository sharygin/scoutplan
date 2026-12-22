# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Calendar settings", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include Warden::Test::Helpers

  let(:unit) { create(:unit, name: "Troop 69") }
  let(:admin) { create(:unit_membership, :admin, unit: unit) }

  before do
    create(:event, :published, unit: unit, title: "Campout", starts_at: 10.days.from_now, ends_at: 11.days.from_now)
    login_as admin.user, scope: :user
  end

  after { Warden.test_reset! }

  def save(settings)
    patch unit_path(unit), params: {settings: {calendar: settings}}
  end

  def feed
    get calendar_feed_unit_events_path(unit, admin.token)
    Icalendar::Calendar.parse(response.body).first
  end

  def feed_event
    feed.events.first
  end

  it "follows the unit's name until changed" do
    expect(feed.x_wr_calname.first).to eq("Troop 69")
    expect(feed_event.summary).to eq("T69 - Campout")
    expect(feed_event.alarms.first.trigger.value_ical).to eq("-PT1H")
  end

  it "uses the unit's own name, prefix and reminder, and marks events as changed" do
    before = feed_event.last_modified
    travel_to(1.hour.from_now) { save(name: "Scouts", show_prefix: "true", prefix: "BSA", reminder: "1d") }

    expect(feed.x_wr_calname.first).to eq("Scouts")
    expect(feed_event.summary).to eq("BSA - Campout")
    expect(feed_event.alarms.first.trigger.value_ical).to eq("-P1D")
    expect(feed_event.last_modified).to be > before
  end

  it "can leave out the prefix and reminder" do
    save(name: "", show_prefix: "false", prefix: "BSA", reminder: "none")

    expect(feed.x_wr_calname.first).to eq("Troop 69")
    expect(feed_event.summary).to eq("Campout")
    expect(feed_event.alarms).to be_empty
  end

  it "shows the saved settings" do
    save(name: "Scouts", show_prefix: "true", prefix: "BSA", reminder: "none")
    get unit_setting_path(unit, category: "calendar")
    page = Capybara.string(response.body)

    expect(page).to have_field("Calendar name", with: "Scouts")
    expect(page).to have_field("Event prefix", with: "BSA")
    expect(page).to have_select("Reminder", selected: "None", options: ["None", "1 hour before", "1 day before"])
    expect(page).to have_text("BSA - Campout")
  end
end
