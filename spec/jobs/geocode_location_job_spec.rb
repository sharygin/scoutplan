# frozen_string_literal: true

require "rails_helper"

RSpec.describe GeocodeLocationJob do
  include ActiveJob::TestHelper

  include_context "with Google Geocoding stubbed"

  around do |example|
    original = ENV.fetch("GOOGLE_API_KEY", nil)
    ENV["GOOGLE_API_KEY"] = "test-key"
    example.run
  ensure
    ENV["GOOGLE_API_KEY"] = original
  end

  let(:location) { FactoryBot.create(:location, address: "123 Main St, Portland, OR") }

  it "stores the coordinates Google finds" do
    stub_geocode(latitude: 45.52, longitude: -122.67)

    described_class.perform_now(location.id)

    expect(location.reload.coordinates).to eq([BigDecimal("45.52"), BigDecimal("-122.67")])
  end

  it "redraws the emailed map of events still to come" do
    stub_geocode
    event = FactoryBot.create(:event, starts_at: 2.days.from_now, ends_at: 2.days.from_now + 2.hours)
    event.event_locations.create!(location: location, location_type: :arrival)
    clear_enqueued_jobs

    described_class.perform_now(location.id)

    expect(GenerateEventStaticMapJob).to have_been_enqueued.with(event.id)
  end

  it "leaves the location alone when Google finds nothing" do
    stub_geocode(status: "ZERO_RESULTS")

    described_class.perform_now(location.id)

    expect(location.reload).not_to be_geocoded
  end

  it "skips a location that already has coordinates" do
    location.update_columns(latitude: 1, longitude: 2)

    described_class.perform_now(location.id)

    expect(a_request(:any, geocode_url)).not_to have_been_made
  end

  it "skips a location that no longer exists" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end
end
