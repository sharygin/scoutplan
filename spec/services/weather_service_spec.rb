# frozen_string_literal: true

require "rails_helper"

RSpec.describe WeatherService, type: :model do
  include_context "with OpenWeather stubbed"

  let(:location) { FactoryBot.create(:location, address: "123 Main St, Paris, KY 40361") }
  let(:service) { WeatherService.new(location) }

  it "asks OpenWeather for the location's city" do
    stub_openweather
    service.current
    expect(WebMock).to have_requested(:get, %r{/data/2\.5/weather})
      .with(query: hash_including("q" => "Paris, KY, US"))
  end

  describe "the city it asks about" do
    def weather_for(address)
      stub_openweather
      WeatherService.new(FactoryBot.create(:location, address: address)).current
    end

    def expect_city(city)
      expect(WebMock).to have_requested(:get, %r{/data/2\.5/weather}).with(query: hash_including("q" => city))
    end

    it "handles a full street address" do
      weather_for("Route 35 & 121 South, Cross River, NY")
      expect_city("Cross River, NY, US")
    end

    it "handles an address that is just a city and state" do
      weather_for("Paris, KY")
      expect_city("Paris, KY, US")
    end

    it "drops a ZIP code after the state" do
      weather_for("Cloverdale, OR 97112")
      expect_city("Cloverdale, OR, US")
    end

    it "skips the weather when there's no city and state to go on" do
      expect(weather_for("Camp Meriwether")).to be_nil
      expect(WebMock).not_to have_requested(:get, openweather_url)
    end
  end

  describe "current" do
    it "returns current conditions" do
      stub_openweather
      expect(service.current.city.name).to eq("Paris")
    end

    it "is nil when the city is unknown" do
      not_found = { cod: "404", message: "city not found" }.to_json
      stub_request(:get, openweather_url).to_return(status: 404, body: not_found)
      expect(service.current).to be_nil
    end

    it "is nil without calling OpenWeather when no key is configured" do
      ENV.delete("OPENWEATHER_API_KEY")
      expect(service.current).to be_nil
      expect(WebMock).not_to have_requested(:get, openweather_url)
    end
  end

  describe "forecast" do
    it "returns an array of conditions" do
      stub_openweather
      expect(service.forecast).to be_a(Array)
      expect(service.forecast.first).to be_a(OpenWeatherMap::WeatherConditions)
    end
  end

  describe "daily_forecast" do
    it "returns a hash of daily forecasts" do
      stub_openweather
      expect(service.daily_forecast).to be_a(Hash)
      expect(service.daily_forecast.values.first.temp_max).to eq(66.0)
    end

    it "is empty when the forecast can't be had" do
      stub_request(:get, openweather_url).to_timeout
      expect(service.daily_forecast).to eq({})
    end
  end

  describe "caching" do
    around do |example|
      original = Rails.cache
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      example.run
    ensure
      Rails.cache = original
    end

    it "reuses a reply instead of calling OpenWeather on every page view" do
      stub_openweather
      2.times { WeatherService.new(location).current }
      expect(WebMock).to have_requested(:get, %r{/data/2\.5/weather}).once
    end

    it "remembers a failure briefly so an outage doesn't slow every page view" do
      stub_request(:get, openweather_url).to_timeout
      2.times { expect(WeatherService.new(location).current).to be_nil }
      expect(WebMock).to have_requested(:get, %r{/data/2\.5/weather}).once
    end
  end
end
