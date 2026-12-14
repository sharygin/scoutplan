# frozen_string_literal: true

require "rails_helper"
require "webmock"

RSpec.describe Location::MapImage do
  include ActiveJob::TestHelper

  let(:location) do
    FactoryBot.create(:location, address: "123 Main St, Portland, OR", latitude: 45.52, longitude: -122.67)
  end

  context "with a Mapbox token" do
    include_context "with a Mapbox token"

    it "asks Mapbox for a pin at the coordinates, zoomed to the streets" do
      expect(location.map_image_url).to eq(
        "https://api.mapbox.com/styles/v1/mapbox/streets-v12/static/pin-l+e11d48(-122.67,45.52)/" \
        "-122.67,45.52,14/600x300@2x?access_token=pk.test-token"
      )
    end

    it "zooms out a little for the event page's wide strip" do
      expect(location.map_image_url(:wide_map_image)).to eq(
        "https://api.mapbox.com/styles/v1/mapbox/streets-v12/static/pin-l+e11d48(-122.67,45.52)/" \
        "-122.67,45.52,13.5/800x200@2x?access_token=pk.test-token"
      )
    end

    it "has nothing to ask for without coordinates" do
      location.update_columns(latitude: nil, longitude: nil)

      expect(location.map_image_url).to be_nil
    end

    it "stores the images Mapbox sends" do
      WebMock.enable!
      WebMock.stub_request(:get, %r{\Ahttps://api\.mapbox\.com/styles/}).to_return(body: "png-bytes")

      location.refresh_map_image

      expect(location.reload.map_image.download).to eq("png-bytes")
      expect(location.wide_map_image.download).to eq("png-bytes")
    ensure
      WebMock.reset!
      WebMock.disable!
    end

    it "drops the images of a place that has lost its coordinates" do
      location.map_image.attach(io: StringIO.new("png"), filename: "map.png")
      location.wide_map_image.attach(io: StringIO.new("png"), filename: "map.png")
      location.update_columns(latitude: nil, longitude: nil)

      location.refresh_map_image

      expect(location.reload.map_image).not_to be_attached
      expect(location.wide_map_image).not_to be_attached
    end

    it "makes a new image when the coordinates change" do
      expect { location.update!(latitude: 45.6, longitude: -122.7) }
        .to have_enqueued_job(LocationMapImageJob).with(location.id)
    end

    it "keeps the image when something else changes" do
      location

      expect { location.update!(phone: "503-555-0100") }.not_to have_enqueued_job(LocationMapImageJob)
    end
  end

  context "without a Mapbox token" do
    it "has nothing to ask for" do
      expect(location.map_image_url).to be_nil
    end
  end
end
