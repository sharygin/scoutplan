# frozen_string_literal: true

require "rails_helper"

RSpec.describe WeatherHelper, type: :helper do
  # Checked against Font Awesome Free 6 and 7's icon metadata (solid style).
  let(:free_icons) do
    %w[fa-sun fa-moon fa-cloud-sun fa-cloud fa-smog fa-cloud-rain fa-cloud-sun-rain
       fa-cloud-showers-heavy fa-icicles fa-snowflake fa-cloud-bolt fa-cloud-meatball]
  end

  let(:summaries) { WeatherService.constants.map { |name| WeatherService.const_get(name) }.grep(WeatherService::Summary) }

  around do |example|
    original = ENV.fetch("FONT_AWESOME_PRO", nil)
    example.run
  ensure
    ENV["FONT_AWESOME_PRO"] = original
  end

  describe "#weather_icon" do
    it "uses only Font Awesome Free icons by default" do
      ENV.delete("FONT_AWESOME_PRO")
      expect(summaries.map { |summary| helper.weather_icon(summary) }).to all(be_in(free_icons))
    end

    it "uses the more specific Pro icons when the kit is Pro" do
      ENV["FONT_AWESOME_PRO"] = "true"
      expect(helper.weather_icon(WeatherService::SLEET)).to eq("fa-cloud-sleet")
      expect(helper.weather_icon(WeatherService::SUNNY)).to eq("fa-sun")
    end
  end

  describe "#weather_precipitation" do
    it "shows inches, trimmed" do
      formatted = [0, 0.004, 0.25, 1.5].map { |inches| helper.weather_precipitation(inches) }
      expect(formatted).to eq(["0″", "0″", "0.25″", "1.5″"])
    end
  end
end
