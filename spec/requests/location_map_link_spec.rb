# frozen_string_literal: true

require "rails_helper"

describe "larger map link in the address book", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }

  before { login_as(admin.user, scope: :user) }

  def map_link
    Nokogiri::HTML(response.body).at_css("a#location_map_link")
  end

  it "links to Google Maps, with Apple Maps for iPhones and iPads" do
    location = FactoryBot.create(:location, unit: unit, name: "St Thomas More", map_name: "",
                                            address: "3525 SW Patton Rd, Portland, OR")

    get "/u/#{unit.to_param}/locations/#{location.id}/edit"

    expect(map_link.text).to include("View a larger map")
    expect(map_link["href"]).to start_with("https://www.google.com/maps/search/?api=1&query=St+Thomas+More")
    expect(map_link["data-map-link-apple-url-value"]).to start_with("https://maps.apple.com/?q=St+Thomas+More")
  end

  it "has no link for a place that can't be found on a map" do
    location = FactoryBot.create(:location, unit: unit, name: "Troop hut", map_name: "", address: "")

    get "/u/#{unit.to_param}/locations/#{location.id}/edit"

    expect(map_link).to be_nil
  end
end
