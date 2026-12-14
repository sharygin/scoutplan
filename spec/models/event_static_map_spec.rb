# frozen_string_literal: true

require "rails_helper"
require "webmock"
require "webmock/rspec/matchers"

RSpec.describe Event::StaticMappable do
  let(:unit) { FactoryBot.create(:unit) }
  let(:event) { FactoryBot.create(:event, unit: unit).tap { |event| event.event_locations.destroy_all } }
  let(:location) do
    FactoryBot.create(:location, unit: unit, address: "123 Main St, Portland, OR", latitude: 45.52, longitude: -122.67)
  end

  before { event.event_locations.create!(location: location, location_type: :arrival) }

  def reloaded_event
    Event.find(event.id)
  end

  context "with a Mapbox token" do
    include_context "with a Mapbox token"

    it "draws a pin at the location's coordinates" do
      expect(reloaded_event.map_url).to eq(
        "https://api.mapbox.com/styles/v1/mapbox/streets-v12/static/pin-l+e11d48(-122.67,45.52)/" \
        "-122.67,45.52,10/500x300@2x?access_token=pk.test-token"
      )
    end

    it "has no map until the location has coordinates" do
      location.update_columns(latitude: nil, longitude: nil)

      expect(reloaded_event.map_url).to be_nil
    end

    it "drops an old map when there is nothing to draw" do
      event.static_map.attach(io: StringIO.new("png"), filename: "map.png")
      location.update_columns(latitude: nil, longitude: nil)

      reloaded_event.generate_static_map

      expect(reloaded_event.static_map).not_to be_attached
    end

    it "saves the image Mapbox sends" do
      WebMock.enable!
      WebMock.stub_request(:get, %r{\Ahttps://api\.mapbox\.com/styles/}).to_return(body: "png-bytes")

      reloaded_event.generate_static_map

      expect(reloaded_event.static_map.download).to eq("png-bytes")
    ensure
      WebMock.reset!
      WebMock.disable!
    end
  end

  context "without a Mapbox token" do
    it "uses Google's Static Maps API" do
      expect(reloaded_event.map_url).to start_with("https://maps.googleapis.com/maps/api/staticmap?")
    end
  end
end
