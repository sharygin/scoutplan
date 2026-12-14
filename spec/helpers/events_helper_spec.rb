# frozen_string_literal: true

require "rails_helper"

RSpec.describe EventsHelper, type: :helper do
  describe "event_map_url" do
    let(:unit) { FactoryBot.create(:unit) }
    let(:event) do
      FactoryBot.create(:event, unit: unit).tap { |event| event.event_locations.destroy_all }
    end

    def add_location(type, name:, address:, map_name: "")
      location = FactoryBot.create(:location, unit: unit, name: name, map_name: map_name, address: address)
      event.event_locations.create!(location: location, location_type: type)
    end

    def query_of(url)
      Rack::Utils.parse_query(URI(url).query)
    end

    it "searches for the arrival location by site name and address" do
      add_location(:arrival, name: "Troop hut", address: "123 Main St, Portland, OR 97201")

      url = helper.event_map_url(event)
      expect(url).to start_with("https://www.google.com/maps/search/?")
      expect(query_of(url)).to eq("api" => "1", "query" => "Troop hut, 123 Main St, Portland, OR 97201")
    end

    it "searches for an activity location when there is no arrival" do
      add_location(:activity, name: "Campsite", address: "Silver Falls State Park, OR")

      expect(query_of(helper.event_map_url(event))["query"]).to eq("Campsite, Silver Falls State Park, OR")
    end

    it "gives directions from the departure point through each stop" do
      add_location(:departure, name: "Church lot", address: "1 Oak Ave, Portland, OR")
      add_location(:arrival, name: "Trailhead", address: "Multnomah Falls, OR")
      add_location(:activity, name: "Campsite", address: "Silver Falls State Park, OR")

      url = helper.event_map_url(event)
      expect(url).to start_with("https://www.google.com/maps/dir/?")
      expect(query_of(url)).to eq(
        "api"         => "1",
        "origin"      => "Church lot, 1 Oak Ave, Portland, OR",
        "waypoints"   => "Trailhead, Multnomah Falls, OR",
        "destination" => "Campsite, Silver Falls State Park, OR"
      )
    end
  end

  describe "event_apple_map_url" do
    let(:unit) { FactoryBot.create(:unit) }
    let(:event) do
      FactoryBot.create(:event, unit: unit).tap { |event| event.event_locations.destroy_all }
    end

    def add_location(type, name:, address:)
      location = FactoryBot.create(:location, unit: unit, name: name, map_name: "", address: address)
      event.event_locations.create!(location: location, location_type: type)
    end

    def query_of(url)
      Rack::Utils.parse_query(URI(url).query)
    end

    it "searches for the arrival location" do
      add_location(:arrival, name: "Troop hut", address: "123 Main St, Portland, OR 97201")

      url = helper.event_apple_map_url(event)
      expect(url).to start_with("https://maps.apple.com/?")
      expect(query_of(url)).to eq("q" => "Troop hut, 123 Main St, Portland, OR 97201")
    end

    it "gives directions from the departure point to the last stop" do
      add_location(:departure, name: "Church lot", address: "1 Oak Ave, Portland, OR")
      add_location(:arrival, name: "Trailhead", address: "Multnomah Falls, OR")
      add_location(:activity, name: "Campsite", address: "Silver Falls State Park, OR")

      expect(query_of(helper.event_apple_map_url(event))).to eq(
        "saddr" => "Church lot, 1 Oak Ave, Portland, OR",
        "daddr" => "Campsite, Silver Falls State Park, OR"
      )
    end
  end

  describe "location map links" do
    let(:location) do
      FactoryBot.build(:location, name: "St Thomas More", map_name: "STM", address: "3525 SW Patton Rd, Portland, OR")
    end

    it "searches Google Maps for the site name and address" do
      url = helper.location_map_url(location)

      expect(url).to start_with("https://www.google.com/maps/search/?")
      expect(Rack::Utils.parse_query(URI(url).query))
        .to eq("api" => "1", "query" => "St Thomas More, 3525 SW Patton Rd, Portland, OR")
    end

    it "searches Apple Maps for the same place" do
      url = helper.location_apple_map_url(location)

      expect(url).to start_with("https://maps.apple.com/?")
      expect(Rack::Utils.parse_query(URI(url).query)).to eq("q" => "St Thomas More, 3525 SW Patton Rd, Portland, OR")
    end
  end
end
