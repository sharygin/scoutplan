# frozen_string_literal: true

require "rails_helper"

describe "location coordinates in the address book", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }

  before { login_as(admin.user, scope: :user) }

  def coordinates_button
    Nokogiri::HTML(response.body).at_css("button[data-controller='clipboard']:has(#location_coordinates)")
  end

  it "shows a location's coordinates, ready to copy" do
    location = FactoryBot.create(:location, unit: unit, latitude: 45.523064, longitude: -122.676483)

    get "/u/#{unit.to_param}/locations/#{location.id}/edit"

    expect(coordinates_button.at_css("#location_coordinates").text).to eq("45.523064, -122.676483")
    expect(coordinates_button["data-clipboard-text-value"]).to eq("45.523064, -122.676483")
  end

  it "shows nothing for a location without coordinates" do
    location = FactoryBot.create(:location, unit: unit, latitude: nil, longitude: nil)

    get "/u/#{unit.to_param}/locations/#{location.id}/edit"

    expect(coordinates_button).to be_nil
  end
end
