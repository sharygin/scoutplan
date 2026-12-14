# frozen_string_literal: true

module Event::StaticMappable
  extend ActiveSupport::Concern

  included do
    # the memo below suppresses duplicate enqueues within one save cycle; clear
    # it on each save so a long-lived instance can still queue again later
    before_save { @static_map_job_enqueued = false }
  end

  MAP_BASE_URL = "https://maps.googleapis.com/maps/api/staticmap"
  MAPBOX_STATIC_URL = "https://api.mapbox.com/styles/v1/mapbox/streets-v12/static"
  MAP_SIZE = "500x300"
  MAP_ZOOM = 10
  MAP_FILENAME = "map.png"

  def enqueue_static_map_job
    GenerateEventStaticMapJob.perform_later(id)
  end

  # an event has exactly one static map, so saving several locations in one go
  # should not queue several regenerations
  def enqueue_static_map_job_once
    return if @static_map_job_enqueued

    @static_map_job_enqueued = true
    enqueue_static_map_job
  end

  # With no map to draw (yet), drop an old one rather than show the wrong place.
  # A location's coordinates arriving later queues this again (Location#geocode).
  def generate_static_map
    url = map_url
    return static_map.purge if url.nil? && static_map.attached?
    return if url.nil?

    downloaded_image = URI.parse(url).open
    static_map.attach(io: downloaded_image, filename: MAP_FILENAME)
  end

  # Mapbox when MAPBOX_TOKEN is set, Google's Static Maps API otherwise
  def map_url
    ENV["MAPBOX_TOKEN"].present? ? mapbox_map_url : google_map_url
  end

  private

  # a pin at the primary location's coordinates, at twice the pixels for sharp screens
  def mapbox_map_url
    location = primary_location
    return unless location&.geocoded?

    position = [location.longitude, location.latitude].map { |degrees| degrees.to_d.to_s("F") }.join(",")
    token = CGI.escape(ENV.fetch("MAPBOX_TOKEN"))
    "#{MAPBOX_STATIC_URL}/pin-l+e11d48(#{position})/#{position},#{MAP_ZOOM}/#{MAP_SIZE}@2x?access_token=#{token}"
  end

  def google_map_url
    return unless map_address.present?

    query = CGI.escape(map_address.delete(","))
    params = "key=#{ENV.fetch("GOOGLE_API_KEY", nil)}&center=#{query}&zoom=#{MAP_ZOOM}&size=#{MAP_SIZE}"
    params += "&markers=color:red%7C#{query}"
    "#{MAP_BASE_URL}?#{params}"
  end
end
