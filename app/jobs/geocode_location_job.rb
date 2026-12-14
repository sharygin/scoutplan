# frozen_string_literal: true

# Looks up a location's coordinates after its address changes. See Location#geocode.
class GeocodeLocationJob < ApplicationJob
  queue_as :default

  def perform(location_id)
    location = Location.find_by(id: location_id)
    return if location.nil? || location.geocoded?

    location.geocode
  end
end
