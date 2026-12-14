# frozen_string_literal: true

require "rails_helper"
require "webmock"

RSpec.describe LocationMapImageJob do
  include_context "with a Mapbox token"

  let(:location) { FactoryBot.create(:location, latitude: 45.52, longitude: -122.67) }

  around do |example|
    WebMock.enable!
    example.run
  ensure
    WebMock.reset!
    WebMock.disable!
  end

  it "stores the location's map image" do
    WebMock.stub_request(:get, %r{\Ahttps://api\.mapbox\.com/}).to_return(body: "png-bytes")

    described_class.perform_now(location.id)

    expect(location.reload.map_image).to be_attached
  end

  it "gives up quietly when Mapbox refuses the token" do
    WebMock.stub_request(:get, %r{\Ahttps://api\.mapbox\.com/}).to_return(status: 401)

    expect { described_class.perform_now(location.id) }.not_to raise_error
    expect(location.reload.map_image).not_to be_attached
  end

  it "skips a location that no longer exists" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end
end
