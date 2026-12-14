# frozen_string_literal: true

# Sets MAPBOX_TOKEN for an example, so maps come from Mapbox instead of Google.
RSpec.shared_context "with a Mapbox token" do
  around do |example|
    original = ENV.fetch("MAPBOX_TOKEN", nil)
    ENV["MAPBOX_TOKEN"] = "pk.test-token"
    example.run
  ensure
    ENV["MAPBOX_TOKEN"] = original
  end
end
