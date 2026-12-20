# frozen_string_literal: true

require "rails_helper"

# The organizer chip in event reminders, as in the weekly digest (#68)
RSpec.describe EventReminderMailer, type: :mailer do
  let(:unit) { FactoryBot.create(:unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit) }
  let(:member) { FactoryBot.create(:member, unit: unit) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, title: "Wreath Sale",
      starts_at: 3.days.from_now, ends_at: 3.days.from_now + 8.hours)
  end

  before { event.event_organizers.create!(unit_membership: organizer) }

  def reminder(recipient)
    described_class.with(recipient: recipient, event: event).event_reminder_notification
  end

  it "marks the event for its organizer, in both parts" do
    mail = reminder(organizer)

    badge = Nokogiri::HTML(mail.html_part.body.decoded).css("span").find { |s| s.text.strip == "Organizer" }
    expect(badge["style"]).to include("#fdf4ff")
    expect(mail.text_part.body.decoded).to include("Wreath Sale (you're organizing)")
  end

  it "leaves it off for everyone else" do
    mail = reminder(member)

    expect(Nokogiri::HTML(mail.html_part.body.decoded).css("span").map { |s| s.text.strip }).not_to include("Organizer")
    expect(mail.text_part.body.decoded).not_to include("you're organizing")
  end
end
