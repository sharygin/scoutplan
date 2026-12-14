# frozen_string_literal: true

require "open-uri"

# Small maps of the place, fetched once from Mapbox's Static Images API and
# kept as attachments, so pages show a stored image rather than load an
# interactive map. Remade when the coordinates change; needs MAPBOX_TOKEN.
module Location::MapImage
  extend ActiveSupport::Concern

  MAPBOX_STATIC_URL = "https://api.mapbox.com/styles/v1/mapbox/streets-v12/static"
  # One image per shape a page shows, so none is cropped to a sliver of itself.
  # Sizes are fetched at twice the pixels (@2x), so they stay sharp on phones.
  #   map_image:      the address book, about as wide as it is shown, twice as wide as tall
  #   wide_map_image: the event page's short strip across its main column, zoomed out a
  #                   little to show the neighbourhood around the pin
  MAP_IMAGES = {
    map_image:      { size: "600x300", zoom: 14 },
    wide_map_image: { size: "800x200", zoom: 13.5 }
  }.freeze
  MAP_FILENAME = "map.png"
  TIMEOUT = 10

  included do
    MAP_IMAGES.each_key { |kind| has_one_attached kind }
    after_commit :refresh_map_image_later, on: [:create, :update], if: :moved?
  end

  # a pin at the coordinates, or nil without a token or coordinates
  def map_image_url(kind = :map_image)
    token = ENV.fetch("MAPBOX_TOKEN", nil).presence
    return unless token && geocoded?

    shape = MAP_IMAGES.fetch(kind)
    position = [longitude, latitude].map { |degrees| degrees.to_d.to_s("F") }.join(",")
    "#{MAPBOX_STATIC_URL}/pin-l+e11d48(#{position})/#{position},#{shape[:zoom]}/#{shape[:size]}@2x" \
      "?access_token=#{CGI.escape(token)}"
  end

  # Fetches and stores the images. A place that has lost its coordinates drops
  # its old images rather than show the wrong spot.
  def refresh_map_image
    MAP_IMAGES.each_key do |kind|
      attachment = public_send(kind)
      next attachment.purge if !geocoded? && attachment.attached?

      url = map_image_url(kind)
      next if url.nil?

      image = URI.parse(url).open(open_timeout: TIMEOUT, read_timeout: TIMEOUT)
      attachment.attach(io: image, filename: MAP_FILENAME, content_type: "image/png")
    end
  end

  def refresh_map_image_later
    LocationMapImageJob.perform_later(id)
  end

  private

  def moved?
    saved_change_to_latitude? || saved_change_to_longitude?
  end
end
