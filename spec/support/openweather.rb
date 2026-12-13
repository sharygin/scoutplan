# frozen_string_literal: true

require "webmock"
require "webmock/rspec/matchers"

# Fakes OpenWeather for specs that touch WeatherService. Real HTTP is blocked inside the
# context, so nothing reaches the actual API, and the key is set to a dummy value; specs
# that need it missing can delete it.
RSpec.shared_context "with OpenWeather stubbed" do
  include WebMock::API
  include WebMock::Matchers

  let(:openweather_url) { %r{\Ahttps://api\.openweathermap\.org/} }

  around do |example|
    original_key = ENV.fetch("OPENWEATHER_API_KEY", nil)
    ENV["OPENWEATHER_API_KEY"] = "test-key"
    WebMock.enable!
    WebMock.disable_net_connect!(allow_localhost: true)
    example.run
  ensure
    WebMock.reset!
    WebMock.allow_net_connect!
    ENV["OPENWEATHER_API_KEY"] = original_key
  end

  def openweather_conditions(time, main: "Clear", temp_min: 52.0, temp_max: 66.0)
    {
      dt:      time.to_i,
      weather: [{ main: main, description: main.downcase, icon: "01d" }],
      main:    { temp: (temp_min + temp_max) / 2, temp_min: temp_min, temp_max: temp_max,
                 pressure: 1015, humidity: 40 },
      wind:    { speed: 4.6, deg: 300 },
      clouds:  { all: 0 }
    }
  end

  # Answers both endpoints the way OpenWeather does: current conditions, plus a forecast of
  # three-hourly entries for the next five days (or at the times given).
  def stub_openweather(city: "Paris", forecast_times: nil)
    coord = { lon: -84.25, lat: 38.21 }
    current = openweather_conditions(Time.current).merge(name: city, coord: coord, sys: { country: "US" })
    forecast_times ||= (1..40).map { |n| Time.current + (n * 3).hours }

    stub_request(:get, %r{api\.openweathermap\.org/data/2\.5/weather})
      .to_return(status: 200, body: current.to_json)
    stub_request(:get, %r{api\.openweathermap\.org/data/2\.5/forecast})
      .to_return(status: 200, body: { city: { name: city, coord: coord, country: "US" },
                                      list: forecast_times.map { |t| openweather_conditions(t) } }.to_json)
  end
end
