# frozen_string_literal: true

require "rails_helper"

# Weeks start on Monday, so a month beginning on a Sunday needs a week with only that day in it
describe "the first day of the month on the calendar", type: :request do
  let(:member) { FactoryBot.create(:member) }

  before { login_as(member.user, scope: :user) }

  # November 2026 begins on a Sunday, June 2026 on a Monday, August 2026 on a Saturday
  [[2026, 11], [2026, 6], [2026, 8]].each do |year, month|
    it "is shown for #{Date.new(year, month).strftime("%B %Y (a %A)")}" do
      get calendar_unit_events_path(member.unit, year: year, month: month)

      days = Nokogiri::HTML(response.body).css("[data-cal-date]").map { |cell| Date.parse(cell["data-cal-date"]) }
      expect(days).to include(Date.new(year, month, 1), Date.new(year, month, -1))
      expect(days.first).to be_monday
      expect(days.first).to be > Date.new(year, month, 1) - 7
    end
  end
end
