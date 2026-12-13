# frozen_string_literal: true

require "rails_helper"

# The event page shows a weather box for events with a place it can find. Weather is an optional
# extra: when Open-Meteo can't be reached or answers oddly, the page should still load, just
# without the weather.
describe "event page weather", type: :request do
  include_context "with Open-Meteo stubbed"

  let(:member) { FactoryBot.create(:member) }
  let(:unit) { member.unit }
  let(:event) do
    FactoryBot.create(:event, :published, unit: unit, title: "Spring Campout",
                                          starts_at: 3.days.from_now, ends_at: 3.days.from_now + 2.hours)
  end

  before do
    event.primary_location.update!(address: "123 Main St, Paris, KY 40361", latitude: nil, longitude: nil)
    login_as(member.user, scope: :user)
  end

  def visit_event
    get "/u/#{unit.to_param}/schedule/#{event.to_param}"
  end

  it "shows the weather when Open-Meteo answers" do
    stub_open_meteo(codes: [0, 0, 61, 63])
    visit_event

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Paris, KY Weather")
    expect(response.body).to include("Now")
    expect(response.body).to include("Light rain") # day 2
    expect(response.body).not_to include("fa-cloud-drizzle") # a Pro icon, off by default
    expect(response.body).to include("3pm")              # the high's time
    expect(response.body).to include("1pm")              # peak UV
    expect(response.body).to include('title="Good">45<') # AQI
  end

  it "shows two days before the event, through its end, and highlights its days" do
    stub_open_meteo
    event.update!(starts_at: 5.days.from_now, ends_at: 6.days.from_now)
    visit_event

    expect(response.body.scan('class="weather-day ').size).to eq(4)
    expect(response.body.scan("event-day font-semibold").size).to eq(2)
    expect(response.body).not_to include("The forecast only reaches")
  end

  it "notes when the event runs past the forecast" do
    stub_open_meteo
    event.update!(starts_at: 14.days.from_now, ends_at: 20.days.from_now)
    visit_event

    expect(response.body).to include("Paris, KY Weather")
    expect(response.body).to include("The forecast only reaches")
  end

  it "leaves the weather out, without calling Open-Meteo, for an event beyond the forecast" do
    stub_open_meteo
    event.update!(starts_at: 3.weeks.from_now, ends_at: 3.weeks.from_now + 2.hours)
    visit_event

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Paris, KY Weather")
    expect(WebMock).not_to have_requested(:get, open_meteo_url)
  end

  it "still loads, without weather, when Open-Meteo can't be reached" do
    stub_request(:get, open_meteo_url).to_timeout
    visit_event

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Spring Campout")
    expect(response.body).not_to include("Paris, KY Weather")
  end

  it "still loads, without weather, when Open-Meteo is rate-limiting" do
    too_many = { error: true, reason: "Too many requests" }.to_json
    stub_request(:get, open_meteo_url).to_return(status: 429, body: too_many)
    visit_event

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Paris, KY Weather")
  end

  it "still loads, without weather, when Open-Meteo sends back something unexpected" do
    stub_request(:get, open_meteo_url).to_return(status: 200, body: "<html>Internal Server Error</html>")
    visit_event

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Paris, KY Weather")
  end

  it "still loads, without weather, when the forecast is missing pieces" do
    stub_open_meteo
    stub_request(:get, forecast_url).to_return(status: 200, body: { daily: {} }.to_json)
    visit_event

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Paris, KY Weather")
  end
end
