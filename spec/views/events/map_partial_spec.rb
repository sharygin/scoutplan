# frozen_string_literal: true

require "rails_helper"

describe "events/partials/show/_map", type: :view do
  let(:unit) { FactoryBot.create(:unit) }
  let(:location) do
    FactoryBot.create(:location, unit: unit, address: "123 Main St, Portland, OR", latitude: 45.52, longitude: -122.67)
  end
  let(:event) do
    FactoryBot.create(:event, unit: unit).tap do |event|
      event.event_locations.destroy_all
      event.event_locations.create!(location: location, location_type: :arrival)
    end
  end

  def render_map
    assign(:event, Event.find(event.id))
    render partial: "events/partials/show/map"
    Nokogiri::HTML(rendered)
  end

  context "with a Mapbox token" do
    include_context "with a Mapbox token"

    it "draws a Mapbox map at the arrival location's coordinates" do
      map = render_map.at_css("[data-controller='mapbox-map']")

      expect(map["data-mapbox-map-latitude-value"]).to eq("45.52")
      expect(map["data-mapbox-map-longitude-value"]).to eq("-122.67")
      expect(map["data-mapbox-map-token-value"]).to eq("pk.test-token")
    end

    it "draws nothing until the location has coordinates" do
      location.update_columns(latitude: nil, longitude: nil)

      expect(render_map.at_css("[data-controller='mapbox-map'], iframe")).to be_nil
    end
  end

  context "without a Mapbox token" do
    it "keeps Google's embedded map" do
      expect(render_map.at_css("iframe[src*='google.com/maps/embed']")).to be_present
    end
  end
end
