# frozen_string_literal: true

require "rails_helper"

# The event page shows a weather box for events with a street address. OpenWeather is an
# optional extra: when it can't be reached, or the key is missing or rejected, the page
# should still load, just without the weather.
describe "event page weather", type: :request do
  include_context "with OpenWeather stubbed"

  let(:member) { FactoryBot.create(:member) }
  let(:unit) { member.unit }
  let(:event) { FactoryBot.create(:event, :published, unit: unit, title: "Spring Campout", starts_at: 3.days.from_now) }

  before do
    event.primary_location.update!(address: "123 Main St, Paris, KY 40361")
    login_as(member.user, scope: :user)
  end

  it "shows the weather when OpenWeather answers" do
    stub_openweather

    get "/u/#{unit.to_param}/schedule/#{event.to_param}"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Paris, KY Weather")
  end

  it "still loads, without weather, when the API key isn't configured" do
    ENV.delete("OPENWEATHER_API_KEY")

    get "/u/#{unit.to_param}/schedule/#{event.to_param}"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Spring Campout")
    expect(response.body).not_to include("Weather")
  end

  it "still loads, without weather, when OpenWeather rejects the key" do
    stub_request(:get, openweather_url).to_return(status: 401, body: { cod: 401, message: "Invalid API key" }.to_json)

    get "/u/#{unit.to_param}/schedule/#{event.to_param}"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Paris, KY Weather")
  end

  it "still loads, without weather, when OpenWeather can't be reached" do
    stub_request(:get, openweather_url).to_timeout

    get "/u/#{unit.to_param}/schedule/#{event.to_param}"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Paris, KY Weather")
  end

  it "still loads, without weather, when OpenWeather is rate-limiting" do
    stub_request(:get, openweather_url).to_return(status: 429, body: { cod: 429, message: "Too many requests" }.to_json)

    get "/u/#{unit.to_param}/schedule/#{event.to_param}"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Paris, KY Weather")
  end

  it "still loads, without weather, when OpenWeather sends back something unexpected" do
    stub_request(:get, openweather_url).to_return(status: 500, body: "<html>Internal Server Error</html>")

    get "/u/#{unit.to_param}/schedule/#{event.to_param}"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Paris, KY Weather")
  end
end
