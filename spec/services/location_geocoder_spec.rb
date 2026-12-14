# frozen_string_literal: true

require "rails_helper"

RSpec.describe LocationGeocoder do
  include_context "with Google Places stubbed"

  def look_up(query = "123 Main St, Portland, OR", api_key: "test-key")
    described_class.call(query, api_key: api_key)
  end

  it "returns the coordinates Google finds" do
    stub_places_search(latitude: 45.52, longitude: -122.67)

    result = look_up
    expect(result).to be_found
    expect(result.coordinates).to eq([45.52, -122.67])
    expect(result.status).to eq("found")
  end

  it "sends the query, the key and a field mask asking only for the location" do
    stub_places_search

    look_up("Silver Falls State Park, OR")

    expected = a_request(:post, places_search_url).with(
      body:    { textQuery: "Silver Falls State Park, OR", pageSize: 1 }.to_json,
      headers: { "X-Goog-Api-Key" => "test-key", "X-Goog-FieldMask" => "places.location" }
    )
    expect(expected).to have_been_made.once
  end

  it "makes no request without a key" do
    result = look_up(api_key: nil)

    expect(result).not_to be_found
    expect(result.status).to eq("no GOOGLE_API_KEY")
    expect(a_request(:any, places_search_url)).not_to have_been_made
  end

  it "makes no request for a blank query" do
    expect(look_up("  ").status).to eq("nothing to look up")
    expect(a_request(:any, places_search_url)).not_to have_been_made
  end

  it "reports when nothing matches" do
    stub_places_search(body: {})

    expect(look_up.status).to eq("not found")
  end

  it "passes on Google's reason for a refusal" do
    stub_places_search(status: 403, body: { error: { message: "Places API (New) has not been used in project 123" } })

    result = look_up
    expect(result).not_to be_found
    expect(result.status).to eq("HTTP 403: Places API (New) has not been used in project 123")
  end

  it "reports a network failure instead of raising" do
    stub_request(:post, places_search_url).to_timeout

    expect(look_up.status).to start_with("Net::OpenTimeout")
  end
end
