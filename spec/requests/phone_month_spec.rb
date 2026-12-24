# frozen_string_literal: true

require "rails_helper"

# The month as phones show it: day numbers with dots, and the chosen day's events below
describe "the phone month calendar", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:day) { Date.new(2.years.from_now.year, 3, 13) }

  def event_on(first, last, **options)
    FactoryBot.create(:event, unit: unit, starts_at: first.in_time_zone(unit.time_zone).change(hour: 9),
      ends_at: last.in_time_zone(unit.time_zone).change(hour: 15), **options)
  end

  def month_for(member)
    login_as(member.user, scope: :user)
    get calendar_unit_events_path(unit, year: day.year, month: day.month)
    Nokogiri::HTML(response.body).at_css("#phone_month")
  end

  it "lists an event under each of its days and opens on the first with one" do
    event_on(day, day + 1, title: "Klondike Derby", status: "published")
    month = month_for(admin)

    [day, day + 1].each { |date| expect(month.at_css("section[data-date='#{date}']").text).to include("Klondike Derby") }
    expect(month.at_css("section[data-date='#{day + 2}']").text).not_to include("Klondike Derby")
    expect(month.at_css("button[aria-pressed='true']")["data-date"]).to eq(day.to_s)
    expect(month.css("button[data-date]").size).to eq(31)
  end

  it "leaves drafts out for members" do
    event_on(day, day, title: "Secret Planning", status: "draft")

    expect(month_for(admin).text).to include("Secret Planning")
    expect(month_for(FactoryBot.create(:member, unit: unit)).text).not_to include("Secret Planning")
  end
end
