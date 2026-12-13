# frozen_string_literal: true

require "rails_helper"

RSpec.describe WeatherService, type: :model do
  include_context "with Open-Meteo stubbed"
  include ActiveSupport::Testing::TimeHelpers

  let(:unit) { FactoryBot.create(:unit) }

  def event_on(starts_at, ends_at = starts_at + 2.hours, address: "123 Main St, Paris, KY 40361")
    event = FactoryBot.create(:event, :published, unit: unit, starts_at: starts_at, ends_at: ends_at)
    event.primary_location.update!(address: address, latitude: nil, longitude: nil)
    event.reload
  end

  def expect_forecast_requested(**params)
    expect(WebMock).to have_requested(:get, forecast_url).with(query: hash_including(params.transform_values(&:to_s)))
  end

  describe "where it asks about" do
    it "uses the location's own coordinates when it has them" do
      stub_open_meteo
      event = event_on(2.days.from_now)
      event.primary_location.update!(latitude: 45.52, longitude: -122.68)
      WeatherService.new(event.reload).daily_forecast

      expect_forecast_requested(latitude: 45.52, longitude: -122.68)
      expect(WebMock).not_to have_requested(:get, geocoding_url)
    end

    it "finds the city in the right state when the location has no coordinates" do
      stub_open_meteo
      WeatherService.new(event_on(2.days.from_now)).daily_forecast

      expect(WebMock).to have_requested(:get, geocoding_url).with(query: hash_including("name" => "Paris"))
      expect_forecast_requested(latitude: 38.21, longitude: -84.25)
    end

    it "handles an address that is just a city and state, with or without a ZIP code" do
      stub_open_meteo
      ["Paris, KY", "Paris, KY 40361"].each do |address|
        expect(WeatherService.new(event_on(2.days.from_now, address: address)).daily_forecast).not_to be_empty
      end
      expect(WebMock).to have_requested(:get, geocoding_url).with(query: hash_including("name" => "Paris")).twice
    end

    it "skips the weather when there's no city and state to go on" do
      stub_open_meteo
      service = WeatherService.new(event_on(2.days.from_now, address: "Camp Meriwether"))

      expect(service.weather_available?).to be(false)
      expect(service.daily_forecast).to eq([])
      expect(WebMock).not_to have_requested(:get, open_meteo_url)
    end

    it "asks in the unit's time zone" do
      unit.settings(:locale).update!(time_zone: "Pacific Time (US & Canada)")
      stub_open_meteo(time_zone: "America/Los_Angeles")
      WeatherService.new(event_on(2.days.from_now)).daily_forecast

      expect_forecast_requested(timezone: "America/Los_Angeles")
    end
  end

  describe "the days it covers" do
    it "runs from two days before the event through its last day, marking the event's days" do
      stub_open_meteo
      service = WeatherService.new(event_on(5.days.from_now, 7.days.from_now))
      days = service.daily_forecast.map(&:date)

      expect(days.first).to eq(service.event_dates.first - 2)
      expect(days.last).to eq(service.event_dates.last)
      expect(days.count { |date| service.event_day?(date) }).to eq(3)
      expect(service.forecast_ends_before_event?).to be(false)
    end

    it "starts today for an event in the next couple of days" do
      stub_open_meteo
      service = WeatherService.new(event_on(1.day.from_now))

      expect(service.daily_forecast.first.date).to eq(service.today)
    end

    it "says so when the event runs past the forecast" do
      stub_open_meteo
      service = WeatherService.new(event_on(14.days.from_now, 20.days.from_now))

      expect(service.weather_available?).to be(true)
      expect(service.daily_forecast.last.date).to eq(service.last_forecast_date)
      expect(service.forecast_ends_before_event?).to be(true)
    end

    it "skips Open-Meteo for an event beyond the forecast" do
      stub_open_meteo
      service = WeatherService.new(event_on(17.days.from_now))

      expect(service.weather_available?).to be(false)
      expect(service.current).to be_nil
      expect(service.daily_forecast).to eq([])
      expect(WebMock).not_to have_requested(:get, open_meteo_url)
    end

    it "skips Open-Meteo for an event that's over" do
      stub_open_meteo
      service = WeatherService.new(event_on(3.days.ago, 2.days.ago))

      expect(service.weather_available?).to be(false)
      expect(WebMock).not_to have_requested(:get, open_meteo_url)
    end
  end

  describe "each day" do
    it "has the low and high with their times, peak UV and its time, and peak AQI" do
      stub_open_meteo
      day = WeatherService.new(event_on(2.days.from_now)).daily_forecast.first

      expect([day.temp_min, day.temp_min_at.hour]).to eq([52.0, 3])
      expect([day.temp_max, day.temp_max_at.hour]).to eq([66.0, 15])
      expect([day.uv_max, day.uv_max_at.hour]).to eq([6.2, 13])
      expect(day.aqi).to eq(45)
    end

    it "has no AQI past the air quality forecast" do
      stub_open_meteo
      service = WeatherService.new(event_on(9.days.from_now))

      expect(service.daily_forecast.map(&:aqi).uniq).to eq([nil])
    end

    it "has the precipitation, its chance and a summary of the day's weather" do
      stub_open_meteo(codes: [0, 61, 65, 73, 95], precipitation: [0, 0.12, 1.4, 0.3, 0.8])
      days = WeatherService.new(event_on(2.days.from_now, 4.days.from_now)).daily_forecast

      expect(days.map { |day| day.summary.label }).to eq(["Sunny", "Light rain", "Heavy rain", "Snow", "Thunderstorms"])
      expect(days.map(&:precipitation)).to eq([0.0, 0.12, 1.4, 0.3, 0.8])
      expect(days.map(&:precipitation_chance)).to eq([10, 70, 70, 70, 70])
    end

    it "groups hours by day in the unit's time zone" do
      unit.settings(:locale).update!(time_zone: "Pacific Time (US & Canada)")
      travel_to Time.utc(2026, 12, 14, 6, 0) do # 10 PM on Dec 13 in Pacific time
        stub_open_meteo(time_zone: "America/Los_Angeles")
        service = WeatherService.new(event_on(Time.utc(2026, 12, 15, 18, 0)))

        expect(service.today).to eq(Date.new(2026, 12, 13))
        expect(service.daily_forecast.first.date).to eq(Date.new(2026, 12, 13))
        expect(service.daily_forecast.first.temp_max_at.hour).to eq(15)
      end
    end
  end

  describe "summaries" do
    it "bins WMO weather codes the way weather apps do" do
      expect(WeatherService.summary_for(0).label).to eq("Sunny")
      expect(WeatherService.summary_for(0, day: false).label).to eq("Clear")
      expect(WeatherService.summary_for(2).label).to eq("Partly sunny")
      expect(WeatherService.summary_for(63).label).to eq("Rain")
      expect(WeatherService.summary_for(66).label).to eq("Sleet")
      expect(WeatherService.summary_for(75).label).to eq("Heavy snow")
      expect(WeatherService.summary_for(99).label).to eq("Thunderstorms, hail")
    end

    it "names the AQI category" do
      expect(WeatherService.aqi_level(42)[1]).to eq("Good")
      expect(WeatherService.aqi_level(120)[1]).to eq("Unhealthy for sensitive groups")
    end
  end

  describe "failures" do
    it "means no weather when Open-Meteo can't be reached" do
      stub_request(:get, open_meteo_url).to_timeout
      service = WeatherService.new(event_on(2.days.from_now))

      expect(service.current).to be_nil
      expect(service.daily_forecast).to eq([])
    end

    it "still has the forecast without AQI when only air quality fails" do
      stub_open_meteo
      stub_request(:get, air_quality_url).to_return(status: 500, body: "oops")
      days = WeatherService.new(event_on(2.days.from_now)).daily_forecast

      expect(days).not_to be_empty
      expect(days.map(&:aqi).uniq).to eq([nil])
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

    it "reuses replies instead of calling Open-Meteo on every page view" do
      stub_open_meteo
      event = event_on(2.days.from_now)
      2.times { WeatherService.new(event).daily_forecast }

      expect(WebMock).to have_requested(:get, forecast_url).once
      expect(WebMock).to have_requested(:get, geocoding_url).once
    end

    it "remembers a failure briefly so an outage doesn't slow every page view" do
      stub_request(:get, open_meteo_url).to_timeout
      event = event_on(2.days.from_now)
      2.times { expect(WeatherService.new(event).daily_forecast).to eq([]) }

      expect(WebMock).to have_requested(:get, geocoding_url).once
    end
  end
end
