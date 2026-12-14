# frozen_string_literal: true

require "street_address"

# represents a place (typically for an Event)
# :departure, :arrival, :activity are valid keys
class Location < ApplicationRecord
  # a "lat, lng" pair, which older records keep in map_name
  COORDINATE_PAIR = /\A(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)\z/

  belongs_to :unit
  has_many :event_locations, dependent: :destroy
  has_rich_text :organizer_notes
  validates_presence_of :name

  validates :latitude, numericality: {greater_than_or_equal_to: -90, less_than_or_equal_to: 90},
    allow_nil: true
  validates :longitude, numericality: {greater_than_or_equal_to: -180, less_than_or_equal_to: 180},
    allow_nil: true

  # true once we know where this place actually is, rather than only what it is
  # called. A map can be drawn from coordinates without geocoding at render time.
  def geocoded?
    latitude.present? && longitude.present?
  end

  def coordinates
    return unless geocoded?

    [latitude, longitude]
  end

  def full_address
    return map_name.strip.gsub(/,$/, "").gsub(" , ", " ") if map_name.present?

    display_address
  end

  def map_address
    [map_name || name, address].compact.join(", ").strip.gsub(/,$/, "").gsub(" , ", " ")
  end

  # what to search a maps app for: the site name with the address, so the place is
  # found by its address and labelled with the name members know it by (a map may
  # only say "STM" for St Thomas More). With no address, the name on maps, or
  # failing that, the coordinates.
  def map_query
    return name_and_address if address.present?
    return map_name.delete(" ").strip if map_name_coordinates?

    map_name.to_s.strip.presence || coordinates&.join(",")
  end

  def name_and_address
    [name, address].map { |part| part.to_s.strip.delete_suffix(",").strip }.compact_blank.join(", ")
  end

  def map_name_coordinates?
    map_name.to_s.strip.match?(COORDINATE_PAIR)
  end

  def display_name
    name || map_name || address || ""
  end

  # for use in dropdowns
  def display_address
    [name, address].compact.join(", ").strip.gsub(/,$/, "").gsub(" , ", " ")
  end

  def mappable?
    map_query.present?
  end

  def street_address
    @street_address ||= StreetAddress::US.parse(address) || street_address_from_string(address)
  end

  def street_address_from_string(str)
    return nil if str.blank?

    parts = str.split(",").map(&:strip)
    return nil if parts.size < 2

    StreetAddress::US::Address.new(city: parts[0], state: parts[1])
  end
end
