# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Refreshing the calendar feed", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:unit) { create(:unit) }
  let(:member) { create(:unit_membership, unit: unit) }
  let!(:event) do
    create(:event, :published, unit: unit, title: "Campout", starts_at: 10.days.from_now, ends_at: 11.days.from_now)
  end

  def feed_event
    get calendar_feed_unit_events_path(unit, member.token)
    Icalendar::Calendar.parse(response.body).first.events.first
  end

  it "keeps the event's id and reports a change to it" do
    before = feed_event
    travel_to(1.hour.from_now) { event.update!(title: "Campout 🏕️") }
    after = feed_event

    expect(after.uid).to eq(before.uid)
    expect(after.summary).to end_with("Campout 🏕️")
    expect(after.last_modified).to be > before.last_modified
  end

  it "sends nothing to an app that already has the current version" do
    feed_event
    etag = response.headers["ETag"]
    travel_to(1.hour.from_now) do
      get calendar_feed_unit_events_path(unit, member.token), headers: {"If-None-Match" => etag}
    end

    expect(response).to have_http_status(:not_modified)
  end

  it "reports a change to the event's location" do
    location = create(:location, unit: unit)
    event.event_locations.create!(location: location, location_type: "activity")
    before = feed_event.last_modified
    travel_to(1.hour.from_now) { location.update!(name: "Camp Meriwether") }

    expect(feed_event.last_modified).to be > before
  end
end
