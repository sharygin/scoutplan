# frozen_string_literal: true

require "rails_helper"

RSpec.describe LocationGeocoder do
  include_context "with Google Geocoding stubbed"

  def look_up(query = "123 Main St, Portland, OR", api_key: "test-key")
    described_class.call(query, api_key: api_key)
  end

  it "returns the coordinates Google finds" do
    stub_geocode(latitude: 45.52, longitude: -122.67)

    result = look_up
    expect(result).to be_found
    expect(result.coordinates).to eq([45.52, -122.67])
    expect(result.status).to eq("found")
  end

  it "sends the address and the key" do
    stub_geocode

    look_up("Silver Falls State Park, OR")

    expected = a_request(:get, geocode_url).with(query: { address: "Silver Falls State Park, OR", key: "test-key" })
    expect(expected).to have_been_made.once
  end

  it "makes no request without a key" do
    result = look_up(api_key: nil)

    expect(result).not_to be_found
    expect(result.status).to eq("no GOOGLE_API_KEY")
    expect(a_request(:any, geocode_url)).not_to have_been_made
  end

  it "makes no request for a blank query" do
    expect(look_up("  ").status).to eq("nothing to look up")
    expect(a_request(:any, geocode_url)).not_to have_been_made
  end

  it "reports when nothing matches" do
    stub_geocode(status: "ZERO_RESULTS")

    expect(look_up.status).to eq("not found")
  end

  it "passes on Google's reason for a refusal" do
    stub_geocode(status: "REQUEST_DENIED", error_message: "This API project is not authorized to use this API.")

    result = look_up
    expect(result).not_to be_found
    expect(result.status).to eq("REQUEST_DENIED: This API project is not authorized to use this API.")
  end

  it "reports an HTTP error" do
    stub_geocode(http_status: 500)

    expect(look_up.status).to eq("HTTP 500")
  end

  it "reports a network failure instead of raising" do
    stub_request(:get, geocode_url).to_timeout

    expect(look_up.status).to start_with("Net::OpenTimeout")
  end
end
