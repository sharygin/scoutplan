# frozen_string_literal: true

require "rails_helper"

describe "maps in the address book", type: :request do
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

    it "draws the address book's map with Mapbox" do
      get "/u/#{unit.to_param}/locations/#{location.id}/edit"

      expect(page_html.at_css("[data-controller='mapbox-map']")).to be_present
      expect(page_html.at_css("iframe[src*='maps/embed']")).to be_nil
    end

    it "draws no map for a location without coordinates" do
      location.update_columns(latitude: nil, longitude: nil)

      get "/u/#{unit.to_param}/locations/#{location.id}/edit"

      expect(page_html.at_css("[data-controller='mapbox-map'], iframe[src*='maps/embed']")).to be_nil
    end
  end

  context "without a Mapbox token" do
    it "keeps Google's embedded map" do
      get "/u/#{unit.to_param}/locations/#{location.id}/edit"
      expect(page_html.at_css("iframe[src*='google.com/maps/embed']")).to be_present
    end
  end
end
