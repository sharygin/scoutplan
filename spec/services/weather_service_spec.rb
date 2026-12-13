# frozen_string_literal: true

require "rails_helper"

RSpec.describe WeatherService, type: :model do
  include_context "with OpenWeather stubbed"
  include ActiveSupport::Testing::TimeHelpers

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

  describe "for an event" do
    let(:unit) { FactoryBot.create(:unit) }

    def event_on(starts_at, ends_at = starts_at + 2.hours)
      event = FactoryBot.create(:event, :published, unit: unit, starts_at: starts_at, ends_at: ends_at)
      event.primary_location.update!(address: "123 Main St, Paris, KY 40361")
      event.reload
    end

    it "forecasts through the event's last day and marks its days" do
      stub_openweather
      event = event_on(2.days.from_now, 3.days.from_now)
      service = WeatherService.new(event)

      expect(service.weather_available?).to be(true)
      expect(service.daily_forecast.keys.max).to eq(service.event_dates.last)
      expect(service.event_day?(service.event_dates.first)).to be(true)
      expect(service.event_day?(service.today)).to be(false)
      expect(service.forecast_ends_before_event?).to be(false)
    end

    it "says so when the event runs past the forecast" do
      stub_openweather
      service = WeatherService.new(event_on(4.days.from_now, 8.days.from_now))

      expect(service.weather_available?).to be(true)
      expect(service.daily_forecast.keys.max).to be < service.event_dates.last
      expect(service.forecast_ends_before_event?).to be(true)
    end

    it "skips OpenWeather for an event beyond the forecast" do
      stub_openweather
      service = WeatherService.new(event_on(10.days.from_now))

      expect(service.weather_available?).to be(false)
      expect(service.current).to be_nil
      expect(service.daily_forecast).to eq({})
      expect(WebMock).not_to have_requested(:get, openweather_url)
    end

    it "skips OpenWeather for an event that's over" do
      stub_openweather
      service = WeatherService.new(event_on(3.days.ago, 2.days.ago))

      expect(service.weather_available?).to be(false)
      expect(service.daily_forecast).to eq({})
      expect(WebMock).not_to have_requested(:get, openweather_url)
    end

    it "groups the forecast by day in the unit's time zone" do
      unit.settings(:locale).update!(time_zone: "Pacific Time (US & Canada)")
      travel_to Time.utc(2026, 12, 14, 6, 0) do # 10 PM on Dec 13 in Pacific time
        # 9 PM Pacific on Dec 14, which is already Dec 15 in UTC
        stub_openweather(forecast_times: [Time.utc(2026, 12, 15, 5, 0)])
        service = WeatherService.new(event_on(Time.utc(2026, 12, 15, 18, 0)))

        expect(service.today).to eq(Date.new(2026, 12, 13))
        expect(service.daily_forecast.keys).to eq([Date.new(2026, 12, 14)])
      end
    end
  end
end
