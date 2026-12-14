# frozen_string_literal: true

require "webmock"
require "webmock/rspec/matchers"

# Fakes Open-Meteo for specs that touch WeatherService. Real HTTP is blocked inside the context,
# so nothing reaches the actual service.
RSpec.shared_context "with Open-Meteo stubbed" do
  include WebMock::API
  include WebMock::Matchers

  let(:open_meteo_url) { %r{\Ahttps://[a-z-]+\.open-meteo\.com/} }
  let(:forecast_url) { %r{\Ahttps://api\.open-meteo\.com/v1/forecast} }
  let(:air_quality_url) { %r{\Ahttps://air-quality-api\.open-meteo\.com/} }
  let(:geocoding_url) { %r{\Ahttps://geocoding-api\.open-meteo\.com/} }

  around do |example|
    WebMock.enable!
    WebMock.disable_net_connect!(allow_localhost: true)
    example.run
  ensure
    WebMock.reset!
    WebMock.allow_net_connect!
  end

  # Answers the forecast, air quality and geocoding endpoints the way Open-Meteo does, in local
  # time for `time_zone`. Each day is coldest at 3am and warmest at 3pm, with UV peaking at 1pm;
  # air quality only covers the first five days. `codes` and `precipitation` set the days' WMO
  # weather codes and rainfall, in order from today.
  def stub_open_meteo(time_zone: "America/New_York", codes: [], precipitation: [], aqi: 42)
    zone = ActiveSupport::TimeZone[time_zone]
    today = Time.current.in_time_zone(zone).to_date
    days = (0...16).map { |n| today + n }
    hours = days.flat_map { |day| (0..23).map { |hour| [day, hour] } }
    stamp = ->(day, hour) { format("%<day>sT%<hour>02d:00", day: day.iso8601, hour: hour) }

    forecast = {
      timezone: time_zone,
      current:  { time: stamp.call(today, 12), temperature_2m: 59.4, weather_code: 0, is_day: 1 },
      hourly:   {
        time:           hours.map { |day, hour| stamp.call(day, hour) },
        temperature_2m: hours.map { |_day, hour| (59 + (7 * Math.sin((hour - 9) * Math::PI / 12))).round(1) },
        uv_index:       hours.map { |_day, hour| [0, 6.2 * Math.sin((hour - 7) * Math::PI / 12)].max.round(2) }
      },
      daily:    {
        time:                          days.map(&:iso8601),
        weather_code:                  days.each_index.map { |n| codes[n] || 2 },
        precipitation_sum:             days.each_index.map { |n| precipitation[n] || 0.0 },
        precipitation_probability_max: days.each_index.map { |n| precipitation[n].to_f.positive? ? 70 : 10 }
      }
    }
    air_quality = {
      hourly: {
        time:   hours.map { |day, hour| stamp.call(day, hour) },
        us_aqi: hours.map { |day, hour| day < today + 5 ? aqi + (hour / 6) : nil }
      }
    }
    geocoding = {
      results: [
        { name: "Paris", latitude: 48.85, longitude: 2.35, country_code: "FR", admin1: "Île-de-France" },
        { name: "Paris", latitude: 38.21, longitude: -84.25, country_code: "US", admin1: "Kentucky" }
      ]
    }

    stub_request(:get, forecast_url).to_return(status: 200, body: forecast.to_json)
    stub_request(:get, air_quality_url).to_return(status: 200, body: air_quality.to_json)
    stub_request(:get, geocoding_url).to_return(status: 200, body: geocoding.to_json)
  end
end
