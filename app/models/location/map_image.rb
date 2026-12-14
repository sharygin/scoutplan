# frozen_string_literal: true

require "open-uri"

# A small map of the place, fetched once from Mapbox's Static Images API and
# kept as an attachment, so pages show a stored image rather than load an
# interactive map. Remade when the coordinates change; needs MAPBOX_TOKEN.
module Location::MapImage
  extend ActiveSupport::Concern

  MAPBOX_STATIC_URL = "https://api.mapbox.com/styles/v1/mapbox/streets-v12/static"
  MAP_ZOOM = 14
  MAP_SIZE = "600x300" # fetched at twice the pixels (@2x), so it stays sharp on phones
  MAP_FILENAME = "map.png"
  TIMEOUT = 10

  included do
    has_one_attached :map_image
    after_commit :refresh_map_image_later, on: [:create, :update], if: :moved?
  end

  # a pin at the coordinates, or nil without a token or coordinates
  def map_image_url
    token = ENV.fetch("MAPBOX_TOKEN", nil).presence
    return unless token && geocoded?

    position = [longitude, latitude].map { |degrees| degrees.to_d.to_s("F") }.join(",")
    "#{MAPBOX_STATIC_URL}/pin-l+e11d48(#{position})/#{position},#{MAP_ZOOM}/#{MAP_SIZE}@2x" \
      "?access_token=#{CGI.escape(token)}"
  end

  # Fetches and stores the image. A place that has lost its coordinates drops
  # its old image rather than show the wrong spot.
  def refresh_map_image
    return map_image.purge if !geocoded? && map_image.attached?

    url = map_image_url
    return if url.nil?

    image = URI.parse(url).open(open_timeout: TIMEOUT, read_timeout: TIMEOUT)
    map_image.attach(io: image, filename: MAP_FILENAME, content_type: "image/png")
  end

  def refresh_map_image_later
    LocationMapImageJob.perform_later(id)
  end

  private

  def moved?
    saved_change_to_latitude? || saved_change_to_longitude?
  end
end
