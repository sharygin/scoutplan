# frozen_string_literal: true

require "rails_helper"

# "Add to your calendar (.ics)" in reminders and RSVP confirmations (#75)
RSpec.describe "Calendar link in emails", type: :request do
  it "downloads the event" do
    event = FactoryBot.create(:event, :published, title: "Wreath Sale", starts_at: 1.day.from_now, ends_at: 1.day.from_now + 2.hours)
    member = FactoryBot.create(:member, unit: event.unit)
    mail = EventReminderMailer.with(recipient: member, event: event).event_reminder_notification
    link = Nokogiri::HTML(mail.html_part.body.decoded).css("a").find { |a| a.text == "Add to your calendar (.ics)" }

    path = URI(MagicLink.find_by(token: link["href"].split("/").last).path).path
    login_as(member.user, scope: :user)
    get path

    expect(response.media_type).to eq("text/calendar")
    expect(response.body).to include("BEGIN:VEVENT", "Wreath Sale")
  end
end
