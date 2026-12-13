# frozen_string_literal: true

# Weather for an event's location, from Open-Meteo (https://open-meteo.com): free, no API key,
# with an hourly forecast 16 days ahead and an air quality (US AQI) forecast about 5 days ahead.
#
# Weather is an optional extra on the event page, so any failure here (Open-Meteo down, slow or
# rate-limiting, an unexpected reply, a place that can't be found) means "no weather", never an
# error page. Replies are cached so page views don't each call Open-Meteo; failures are cached
# briefly so an outage doesn't slow every page view down by the timeout.
class WeatherService
  FORECAST_URL = "https://api.open-meteo.com/v1/forecast"
  AIR_QUALITY_URL = "https://air-quality-api.open-meteo.com/v1/air-quality"
  GEOCODING_URL = "https://geocoding-api.open-meteo.com/v1/search"

  OPEN_TIMEOUT = 2
  READ_TIMEOUT = 3
  CACHE_TTL = 30.minutes
  GEOCODE_TTL = 30.days
  FAILURE_TTL = 5.minutes

  # The forecast covers today and the next 15 days; air quality, about the next 5.
  FORECAST_DAYS = 16
  AIR_QUALITY_DAYS = 7
  # How many days before the event the forecast starts (from today at the earliest).
  DAYS_BEFORE_EVENT = 2

  # A day's weather in a word or two, with a Font Awesome icon. `icon` is in Font Awesome Free;
  # `pro_icon`, when there is one, is a more specific Pro icon (see WeatherHelper#weather_icon).
  Summary = Struct.new(:label, :icon, :color, :pro_icon)
  Current = Struct.new(:temperature, :summary)
  Day = Struct.new(:date, :summary, :temp_min, :temp_min_at, :temp_max, :temp_max_at,
                   :precipitation, :precipitation_chance, :uv_max, :uv_max_at, :aqi, keyword_init: true)

  SUNNY = Summary.new("Sunny", "fa-sun", "text-amber-500")
  CLEAR_NIGHT = Summary.new("Clear", "fa-moon", "text-paper-500")
  MOSTLY_SUNNY = Summary.new("Mostly sunny", "fa-cloud-sun", "text-amber-500", "fa-sun-cloud")
  PARTLY_SUNNY = Summary.new("Partly sunny", "fa-cloud-sun", "text-amber-500")
  CLOUDY = Summary.new("Cloudy", "fa-cloud", "text-paper-500")
  FOG = Summary.new("Fog", "fa-smog", "text-paper-500", "fa-cloud-fog")
  DRIZZLE = Summary.new("Drizzle", "fa-cloud-rain", "text-sky-600", "fa-cloud-drizzle")
  LIGHT_RAIN = Summary.new("Light rain", "fa-cloud-rain", "text-sky-600", "fa-cloud-drizzle")
  SHOWERS = Summary.new("Showers", "fa-cloud-sun-rain", "text-sky-600")
  RAIN = Summary.new("Rain", "fa-cloud-rain", "text-sky-600")
  HEAVY_RAIN = Summary.new("Heavy rain", "fa-cloud-showers-heavy", "text-sky-700")
  SLEET = Summary.new("Sleet", "fa-icicles", "text-sky-500", "fa-cloud-sleet")
  LIGHT_SNOW = Summary.new("Light snow", "fa-snowflake", "text-sky-400", "fa-cloud-snow")
  SNOW = Summary.new("Snow", "fa-snowflake", "text-sky-500", "fa-cloud-snow")
  HEAVY_SNOW = Summary.new("Heavy snow", "fa-snowflake", "text-sky-600", "fa-snowflakes")
  THUNDERSTORMS = Summary.new("Thunderstorms", "fa-cloud-bolt", "text-indigo-600")
  HAIL = Summary.new("Thunderstorms, hail", "fa-cloud-meatball", "text-indigo-600", "fa-cloud-hail")

  # WMO weather codes, as Open-Meteo reports them; a day's code is its most severe weather.
  SUMMARIES = {
    0 => SUNNY, 1 => MOSTLY_SUNNY, 2 => PARTLY_SUNNY, 3 => CLOUDY,
    45 => FOG, 48 => FOG,
    51 => DRIZZLE, 53 => DRIZZLE, 55 => DRIZZLE, 56 => SLEET, 57 => SLEET,
    61 => LIGHT_RAIN, 63 => RAIN, 65 => HEAVY_RAIN, 66 => SLEET, 67 => SLEET,
    71 => LIGHT_SNOW, 73 => SNOW, 75 => HEAVY_SNOW, 77 => LIGHT_SNOW,
    80 => SHOWERS, 81 => RAIN, 82 => HEAVY_RAIN, 85 => LIGHT_SNOW, 86 => HEAVY_SNOW,
    95 => THUNDERSTORMS, 96 => HAIL, 99 => HAIL
  }.freeze

  # US AQI categories: [highest value, label, text colour]
  AQI_LEVELS = [
    [50, "Good", "text-green-700"],
    [100, "Moderate", "text-yellow-600"],
    [150, "Unhealthy for sensitive groups", "text-orange-600"],
    [200, "Unhealthy", "text-red-600"],
    [300, "Very unhealthy", "text-purple-700"],
    [Float::INFINITY, "Hazardous", "text-rose-900"]
  ].freeze

  def self.summary_for(code, day: true)
    summary = SUMMARIES[code.to_i] || CLOUDY
    !day && summary == SUNNY ? CLEAR_NIGHT : summary
  end

  def self.aqi_level(aqi)
    AQI_LEVELS.find { |max, _label, _color| aqi <= max }
  end

  # Given an Event, the forecast covers the days up to the event's end, and there's no weather
  # at all (and no call to Open-Meteo) when the event is outside the forecast's reach.
  def initialize(arg)
    @event = arg if arg.is_a?(Event)
    @location = arg.primary_location if arg.is_a?(Event)
    @location = arg if arg.is_a?(Location)
    return unless @location.present?

    @city, @state = city_and_state
  end

  def weather_available?
    (@location&.geocoded? || (@city.present? && @state.present?)) && event_in_forecast_range?
  end

  def city_state
    return @location.name if @city.blank? || @state.blank?

    "#{@city}, #{@state}"
  end

  def today
    Time.current.in_time_zone(time_zone).to_date
  end

  def last_forecast_date
    today + (FORECAST_DAYS - 1)
  end

  # The event's days, in its unit's time zone.
  def event_dates
    return unless @event

    first = @event.starts_at.in_time_zone(time_zone).to_date
    last = (@event.ends_at || @event.starts_at).in_time_zone(time_zone).to_date
    first..[first, last].max
  end

  def event_in_forecast_range?
    return true unless event_dates

    event_dates.last >= today && event_dates.first <= last_forecast_date
  end

  def event_day?(date)
    event_dates&.cover?(date) || false
  end

  # The days the box shows: a couple of days before the event (from today), through its end.
  def dates
    return today..(today + 4) unless event_dates

    [today, event_dates.first - DAYS_BEFORE_EVENT].max..[event_dates.last, last_forecast_date].min
  end

  # True when the event runs past the last day the forecast covers.
  def forecast_ends_before_event?
    return false unless event_dates && daily_forecast.any?

    event_dates.last > daily_forecast.last.date
  end

  # Conditions right now, or nil when the weather can't be had.
  def current
    return unless (data = forecast_data) && data["current"]

    Current.new(data["current"]["temperature_2m"],
                self.class.summary_for(data["current"]["weather_code"], day: data["current"]["is_day"] != 0))
  rescue StandardError => e
    log_failure(:current, e)
    nil
  end

  # One Day for each of #dates the forecast covers.
  def daily_forecast
    @daily_forecast ||= build_daily_forecast
  end

  private

  def build_daily_forecast
    return [] unless (data = forecast_data)

    daily = data.fetch("daily")
    hours = hourly_by_date(data.fetch("hourly"))
    aqi = air_quality_by_date

    daily.fetch("time").each_with_index.filter_map do |day, index|
      date = Date.parse(day)
      next unless dates.cover?(date) && hours[date]

      build_day(date, daily, index, hours[date], aqi[date])
    end
  rescue StandardError => e
    log_failure(:forecast, e)
    []
  end

  def build_day(date, daily, index, hours, aqi)
    coldest = hours.min_by { |hour| hour[:temperature] }
    warmest = hours.max_by { |hour| hour[:temperature] }
    sunniest = hours.select { |hour| hour[:uv] }.max_by { |hour| hour[:uv] }

    Day.new(date: date, summary: self.class.summary_for(daily["weather_code"][index]),
            temp_min: coldest[:temperature], temp_min_at: coldest[:time],
            temp_max: warmest[:temperature], temp_max_at: warmest[:time],
            precipitation: daily["precipitation_sum"]&.at(index).to_f,
            precipitation_chance: daily["precipitation_probability_max"]&.at(index),
            uv_max: sunniest&.dig(:uv), uv_max_at: sunniest&.dig(:time), aqi: aqi)
  end

  # { date => [{ time:, temperature:, uv: }, ...] }, from Open-Meteo's local-time hourly series
  def hourly_by_date(hourly)
    zone = Time.find_zone!(time_zone)
    hours = hourly.fetch("time").each_with_index.filter_map do |stamp, index|
      temperature = hourly["temperature_2m"][index]
      next if temperature.nil?

      { time: zone.parse(stamp), temperature: temperature, uv: hourly["uv_index"]&.at(index) }
    end
    hours.group_by { |hour| hour[:time].to_date }
  end

  # { date => highest US AQI that day }
  def air_quality_by_date
    return {} unless (data = air_quality_data)

    hourly = data.fetch("hourly")
    readings = hourly.fetch("time").zip(hourly.fetch("us_aqi")).select { |_stamp, aqi| aqi }
    readings.group_by { |stamp, _aqi| Date.parse(stamp) }
            .transform_values { |day_readings| day_readings.map(&:last).max.round }
  rescue StandardError => e
    log_failure(:air_quality, e)
    {}
  end

  def forecast_data
    return unless weather_available? && coordinates

    @forecast_data ||= fetch_json(
      FORECAST_URL,
      cache_for:          CACHE_TTL,
      latitude:           coordinates[0],
      longitude:          coordinates[1],
      timezone:           tz_identifier,
      current:            "temperature_2m,weather_code,is_day",
      hourly:             "temperature_2m,uv_index",
      daily:              "weather_code,precipitation_sum,precipitation_probability_max",
      temperature_unit:   "fahrenheit",
      precipitation_unit: "inch",
      forecast_days:      FORECAST_DAYS
    )
  end

  def air_quality_data
    return unless coordinates

    @air_quality_data ||= fetch_json(
      AIR_QUALITY_URL,
      cache_for:     CACHE_TTL,
      latitude:      coordinates[0],
      longitude:     coordinates[1],
      timezone:      tz_identifier,
      hourly:        "us_aqi",
      forecast_days: AIR_QUALITY_DAYS
    )
  end

  # [latitude, longitude]: the location's own, or else its city's, found with Open-Meteo's geocoder.
  def coordinates
    return @coordinates if defined?(@coordinates)

    @coordinates = @location.coordinates&.map(&:to_f) || geocode_city
  end

  def geocode_city
    return if @city.blank? || @state.blank?

    data = fetch_json(GEOCODING_URL, cache_for: GEOCODE_TTL, name: @city, count: 10, countryCode: "US",
                                     language: "en", format: "json")
    state_name = StreetAddress::US::STATE_NAMES[@state.upcase]
    match = data&.fetch("results", nil)&.find { |result| result["admin1"].to_s.casecmp?(state_name.to_s) }
    match && [match["latitude"], match["longitude"]]
  end

  # The parsed JSON reply, or nil on any failure. Replies, and briefly failures, are cached.
  def fetch_json(url, cache_for:, **params)
    uri = URI(url)
    uri.query = URI.encode_www_form(params)
    key = "weather/#{Digest::SHA256.hexdigest(uri.to_s)}"

    cached = Rails.cache.read(key)
    return JSON.parse(cached) if cached.present?
    return if cached == ""

    body = request(uri)
    parsed = JSON.parse(body)
    Rails.cache.write(key, body, expires_in: cache_for)
    parsed
  rescue StandardError => e
    log_failure(uri&.host, e)
    Rails.cache.write(key, "", expires_in: FAILURE_TTL) if key
    nil
  end

  def request(uri)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                                                   open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) do |http|
      http.request(Net::HTTP::Get.new(uri))
    end
    raise "#{uri.host} replied #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    response.body
  end

  # The address parser only finds a city and state in a full street address; for "Paris, KY"
  # or "Cloverdale, OR 97112" it returns an address with neither, so fall back to splitting
  # on commas and dropping a trailing ZIP code.
  def city_and_state
    address = @location.street_address
    address = @location.street_address_from_string(@location.address) if address&.city.blank? || address&.state.blank?
    return [] unless address

    [address.city.to_s.strip.presence, address.state.to_s.split.first]
  end

  def time_zone
    @event&.unit&.time_zone.presence || Time.zone.name
  end

  # Open-Meteo wants an IANA name ("America/Los_Angeles"), not a Rails one ("Pacific Time (US & Canada)").
  def tz_identifier
    ActiveSupport::TimeZone[time_zone]&.tzinfo&.identifier || "auto"
  end

  def log_failure(what, error)
    Rails.logger.warn("WeatherService: no #{what} weather for #{city_state}: #{error.class}: #{error.message}")
  end
end
