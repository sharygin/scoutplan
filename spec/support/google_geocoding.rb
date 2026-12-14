# frozen_string_literal: true

require "webmock"
require "webmock/rspec/matchers"

# Fakes Google's Geocoding API for specs that look up coordinates. Real HTTP is
# blocked inside the context, so nothing reaches Google.
RSpec.shared_context "with Google Geocoding stubbed" do
  include WebMock::API
  include WebMock::Matchers

  let(:geocode_url) { %r{\Ahttps://maps\.googleapis\.com/maps/api/geocode/json} }

  around do |example|
    WebMock.enable!
    WebMock.disable_net_connect!(allow_localhost: true)
    example.run
  ensure
    WebMock.reset!
    WebMock.allow_net_connect!
  end

  # Google answers 200 even for a refusal; the body's status says what happened
  def stub_geocode(latitude: 45.523064, longitude: -122.676483, status: "OK", error_message: nil, http_status: 200)
    results = status == "OK" ? [{ geometry: { location: { lat: latitude, lng: longitude } } }] : []
    body = { status: status, results: results, error_message: error_message }.compact
    stub_request(:get, geocode_url).to_return(
      status: http_status, body: body.to_json, headers: { "Content-Type" => "application/json" }
    )
  end
end
