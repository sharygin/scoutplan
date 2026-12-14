# frozen_string_literal: true

require "rails_helper"

describe "map in the address book", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:location) do
    FactoryBot.create(:location, unit: unit, address: "123 Main St, Portland, OR", latitude: 45.52, longitude: -122.67)
  end

  before { login_as(admin.user, scope: :user) }

  def page_html
    Nokogiri::HTML(response.body)
  end

  context "with a Mapbox token" do
    include_context "with a Mapbox token"

    it "shows the stored map image" do
      location.map_image.attach(io: StringIO.new("png"), filename: "map.png", content_type: "image/png")

      get "/u/#{unit.to_param}/locations/#{location.id}/edit"

      expect(page_html.at_css("img[alt='Map of #{location.display_name}']")).to be_present
      expect(page_html.at_css("iframe[src*='maps/embed']")).to be_nil
    end
  end

  context "without a Mapbox token" do
    it "keeps Google's embedded map" do
      get "/u/#{unit.to_param}/locations/#{location.id}/edit"

      expect(page_html.at_css("iframe[src*='google.com/maps/embed']")).to be_present
    end
  end
end
