# frozen_string_literal: true

require "rails_helper"

describe "location addresses", type: :request do
  include ActiveJob::TestHelper

  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }

  around do |example|
    original = ENV.fetch("GOOGLE_API_KEY", nil)
    ENV["GOOGLE_API_KEY"] = "browser-key"
    example.run
  ensure
    ENV["GOOGLE_API_KEY"] = original
  end

  before { login_as(admin.user, scope: :user) }

  def autocomplete_field(html)
    Nokogiri::HTML(html).at_css("[data-controller='address-autocomplete']")
  end

  it "offers address suggestions when adding a location to the address book" do
    get "/u/#{unit.to_param}/locations/new"

    field = autocomplete_field(response.body)
    expect(field["data-address-autocomplete-api-key-value"]).to eq("browser-key")
    expect(field.at_css("input[name='location[address]']")).to be_present
    expect(field.at_css("input[type=hidden][name='location[latitude]']")).to be_present
  end

  it "offers address suggestions when editing a location" do
    location = FactoryBot.create(:location, unit: unit, latitude: 45.5, longitude: -122.6)

    get "/u/#{unit.to_param}/locations/#{location.id}/edit"

    field = autocomplete_field(response.body)
    expect(field.at_css("input[name='location[latitude]']")["value"]).to eq("45.5")
  end

  it "keeps the coordinates of a picked address without looking it up again" do
    expect do
      post "/u/#{unit.to_param}/locations",
           params: { location: { name: "Laurelhurst Park", address: "SE Cesar E Chavez Blvd, Portland, OR",
                               latitude: "45.5216", longitude: "-122.6253" } }
    end.not_to have_enqueued_job(GeocodeLocationJob)

    expect(unit.locations.last.coordinates).to eq([BigDecimal("45.5216"), BigDecimal("-122.6253")])
  end

  it "looks up a typed address that came without coordinates" do
    expect do
      post "/u/#{unit.to_param}/locations",
           params: { location: { name: "Troop hut", address: "123 Main St, Portland, OR",
                                 latitude: "", longitude: "" } }
    end.to have_enqueued_job(GeocodeLocationJob)
  end

  it "accepts coordinates when a location is created from the event form" do
    post "/u/#{unit.to_param}/locations.json",
         params: { location: { name: "Trailhead", address: "Multnomah Falls, OR",
                               latitude: "45.576", longitude: "-122.116" } }

    expect(response).to have_http_status(:created)
    expect(response.parsed_body["geocoded"]).to be(true)
  end
end
