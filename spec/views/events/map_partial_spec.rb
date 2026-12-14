# frozen_string_literal: true

require "rails_helper"

describe "events/partials/show/_map", type: :view do
  include ActiveJob::TestHelper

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

    it "shows the location's stored wide map image" do
      location.wide_map_image.attach(io: StringIO.new("png"), filename: "map.png", content_type: "image/png")

      image = render_map.at_css("img")
      expect(image["src"]).to include("/rails/active_storage/")
      expect(image["alt"]).to eq("Map of #{location.display_name}")
      expect(image["src"]).to include(location.wide_map_image.blob.signed_id)
    end

    it "asks for the wide image of a location that only has the address book's" do
      location.map_image.attach(io: StringIO.new("png"), filename: "map.png", content_type: "image/png")
      clear_enqueued_jobs

      expect(render_map.at_css("img")).to be_nil
      expect(LocationMapImageJob).to have_been_enqueued.with(location.id)
    end

    it "asks for the image, and shows nothing yet, when it hasn't been made" do
      location
      clear_enqueued_jobs

      expect(render_map.at_css("img, iframe")).to be_nil
      expect(LocationMapImageJob).to have_been_enqueued.with(location.id)
    end

    it "shows nothing for a location without coordinates" do
      location.update_columns(latitude: nil, longitude: nil)
      clear_enqueued_jobs

      expect(render_map.at_css("img, iframe")).to be_nil
      expect(LocationMapImageJob).not_to have_been_enqueued
    end
  end

  context "without a Mapbox token" do
    it "keeps Google's embedded map" do
      expect(render_map.at_css("iframe[src*='google.com/maps/embed']")).to be_present
    end
  end
end
