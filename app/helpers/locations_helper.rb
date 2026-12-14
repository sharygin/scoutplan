# frozen_string_literal: true

# helper methods for Locations
module LocationsHelper
  BASE_MAP_URL = "https://www.google.com/maps/embed/v1/place"
  ZOOM_LEVEL = 10
  COORDINATE_PAIR = Location::COORDINATE_PAIR

  # Maps are stored Mapbox images when MAPBOX_TOKEN is set (Location::MapImage),
  # and Google's Maps Embed API otherwise. Mapbox needs the place's coordinates.
  def mapbox_token
    ENV.fetch("MAPBOX_TOKEN", nil).presence
  end

  # The stored Mapbox image of the place. If it hasn't been made yet (an older
  # location, or a fetch that failed), ask for it, at most once an hour, and
  # show nothing this time. kind is one of Location::MapImage::MAP_IMAGES.
  def location_map_image(location, height:, kind: :map_image)
    image = location.public_send(kind)
    if image.attached?
      return image_tag(rails_storage_proxy_path(image),
                       alt: "Map of #{location.display_name}", loading: "lazy",
                       class: "w-full object-cover rounded", style: "height: #{height};")
    end

    request_map_image(location)
    nil
  end

  def request_map_image(location)
    return if location.map_image_url.nil?

    # one job makes every image, so the throttle is per location, not per kind
    return unless Rails.cache.write("location-map-image-requested/#{location.id}", true,
                                    expires_in: 1.hour, unless_exist: true)

    location.refresh_map_image_later
  end

  def location_map_src(location)
    return "" if location.map_address.blank?

    center = map_center(location)
    map_params = if center
      "q=#{escape_location_name(location.address)}&center=#{center}"
    else
      "q=#{escape_location_name(location.map_address)}"
    end

    "#{BASE_MAP_URL}?key=#{ENV.fetch("GOOGLE_API_KEY", nil)}&zoom=#{ZOOM_LEVEL}&#{map_params}"
  end

  # real columns first; map_name is only consulted for records that predate them
  def map_center(location)
    return "#{location.latitude},#{location.longitude}" if location.geocoded?
    return location.map_name if coordinates?(location)

    nil
  end

  # "45.523064, -122.676483", the form maps apps accept when pasted
  def coordinates_label(location)
    location.coordinates&.map { |degrees| degrees.to_d.to_s("F") }&.join(", ")
  end

  def coordinates?(location)
    location.map_name.to_s.match?(COORDINATE_PAIR)
  end

  # gsub! mutated the string it was handed, which for location.address meant
  # stripping commas out of the record in memory
  def escape_location_name(str)
    CGI.escape(str.to_s.delete(","))
  end
end

# https://www.google.com/maps/embed/v1/place?key=snip&zoom=10&q=Eastchester+Memorial&center=40.965426,-73.808857
