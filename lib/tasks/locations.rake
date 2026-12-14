# frozen_string_literal: true

namespace :locations do
  desc "Look up coordinates for every location that has an address but no coordinates yet"
  task geocode: :environment do
    locations = Location.where(latitude: nil).or(Location.where(longitude: nil)).select(&:geocodable?)
    puts "#{locations.size} locations to look up"

    results = locations.map do |location|
      result = location.geocode
      puts "  #{location.id} #{location.name}: #{result.status}"
      result
    end

    puts "Found #{results.count(&:found?)} of #{results.size}"
  end
end
