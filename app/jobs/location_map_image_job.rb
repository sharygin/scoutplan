# frozen_string_literal: true

# Fetches and stores a location's map image. See Location::MapImage.
class LocationMapImageJob < ApplicationJob
  queue_as :default

  def perform(location_id)
    Location.find_by(id: location_id)&.refresh_map_image
  rescue OpenURI::HTTPError, Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
    # a bad token or a Mapbox outage: leave the location without an image and
    # let the next page view ask again, rather than retry here
    Rails.logger.warn("Map image for location #{location_id} failed: #{e.class}: #{e.message}")
  end
end
