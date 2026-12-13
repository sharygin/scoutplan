# frozen_string_literal: true

require "ostruct"

# Encapsulates the OpenWeatherMap API.
#
# Weather is an optional extra on the event page, so any failure here (no key, a rejected key,
# OpenWeather down, slow or rate-limiting, an unexpected reply) means "no weather", never an
# error page. Replies are cached per city so page views don't each call OpenWeather; failures
# are cached briefly so an outage doesn't slow every page view down by the timeout.
class WeatherService
  OPEN_TIMEOUT = 2
  READ_TIMEOUT = 3
  CACHE_TTL = 30.minutes
  FAILURE_TTL = 5.minutes

  def initialize(arg)
    @location = arg.primary_location if arg.is_a?(Event)
    @location = arg if arg.is_a?(Location)
    return unless @location.present?

    @city, @state = city_and_state
    return if @city.blank? || @state.blank?

    @weather_city = "#{@city}, #{@state}, US"
  end

  def weather_available?
    @weather_city.present?
  end

  def city_state
    "#{@city}, #{@state}"
  end

  # Current conditions, or nil when the weather can't be had (see #fetch).
  def current
    parse(:current) { |body| OpenWeatherMap::CurrentWeather.new(body) }
  end

  # An array of three-hourly conditions for the next five days, or nil.
  def forecast
    parse(:forecast) { |body| OpenWeatherMap::Forecast.new(body).forecast }
  end

  def daily_forecast
    result = {}
    return result unless (forecast = self.forecast)

    forecast_by_date = forecast.group_by { |conditions| conditions.time.to_date }
    forecast_by_date.map do |date, conditions|
      day_result = OpenStruct.new
      day_result.main = conditions.map(&:main).tally.min.first
      day_result.temp_min = conditions.map(&:temp_min).min
      day_result.temp_max = conditions.map(&:temp_max).max
      day_result.humidity = conditions.map(&:humidity).sum / conditions.size
      result[date] = day_result
    end
    result
  end

  def icon_class(description)
    case description
    when "Clear"
      "fa-sun"
    when "Clouds"
      "fa-cloud"
    when "Rain"
      "fa-cloud-rain"
    when "Snow"
      "fa-snowflake"
    when "Thunderstorm"
      "fa-bolt"
    when "Mist"
      "fa-smog"
    when "Windy"
      "fa-wind"
    else
      "fa-dash"
    end
  end

  def fa_icon_tag(description)
    classes = icon_class(description)

    "<i class=\"#{classes}\"></i>"
  end

  private

  # The address parser only finds a city and state in a full street address; for "Paris, KY"
  # or "Cloverdale, OR 97112" it returns an address with neither, so fall back to splitting
  # on commas and dropping a trailing ZIP code.
  def city_and_state
    address = @location.street_address
    address = @location.street_address_from_string(@location.address) if address&.city.blank? || address&.state.blank?
    return [] unless address

    [address.city.to_s.strip, address.state.to_s.split.first]
  end

  def parse(kind)
    body = fetch(kind)
    return if body.blank?

    yield body
  rescue StandardError => e
    log_failure(kind, e)
    nil
  end

  def fetch(kind)
    return unless weather_available? && api_key.present?

    key = "weather/#{kind}/#{@weather_city.parameterize}"
    cached = Rails.cache.read(key)
    return cached.presence unless cached.nil?

    body = request(kind)
    Rails.cache.write(key, body, expires_in: CACHE_TTL)
    body
  rescue StandardError => e
    log_failure(kind, e)
    Rails.cache.write(key, "", expires_in: FAILURE_TTL) if key
    nil
  end

  def request(kind)
    uri = URI("#{OpenWeatherMap::Constants::API_URL}#{OpenWeatherMap::Constants::URLS.fetch(kind)}")
    uri.query = URI.encode_www_form(q: @weather_city, appid: api_key, units: "imperial", lang: "en")

    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                               open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) do |http|
      http.request(Net::HTTP::Get.new(uri))
    end
    raise "OpenWeather replied #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    response.body
  end

  def api_key
    ENV["OPENWEATHER_API_KEY"]
  end

  def log_failure(kind, error)
    Rails.logger.warn("WeatherService: no #{kind} weather for #{@weather_city}: #{error.class}: #{error.message}")
  end
end
