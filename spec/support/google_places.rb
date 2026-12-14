# frozen_string_literal: true

require "webmock"
require "webmock/rspec/matchers"

# Fakes Google's Places Text Search for specs that look up coordinates. Real HTTP
# is blocked inside the context, so nothing reaches Google.
RSpec.shared_context "with Google Places stubbed" do
  include WebMock::API
  include WebMock::Matchers

  let(:places_search_url) { "https://places.googleapis.com/v1/places:searchText" }

  around do |example|
    WebMock.enable!
    WebMock.disable_net_connect!(allow_localhost: true)
    example.run
  ensure
    WebMock.reset!
    WebMock.allow_net_connect!
  end

  def stub_places_search(latitude: 45.523064, longitude: -122.676483, status: 200, body: nil)
    body ||= { places: [{ location: { latitude: latitude, longitude: longitude } }] }
    stub_request(:post, places_search_url).to_return(
      status: status, body: body.to_json, headers: { "Content-Type" => "application/json" }
    )
  end
end
