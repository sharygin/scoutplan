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

  # what to search a maps app for: the place's name on maps and its address, or
  # failing both, its coordinates. The site name is the unit's own label for the
  # place ("Troop hut") and can't be found on a map, so it is never used.
  def map_query
    return map_name.delete(" ").strip if map_name_coordinates?

    parts = [map_name, address].map { |part| part.to_s.strip.delete_suffix(",").strip }.compact_blank
    parts.any? ? parts.join(", ") : coordinates&.join(",")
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
