require "rails_helper"

# Mail used to be written in Eastern time whatever the unit's own time zone was.
RSpec.describe "Time zones in email", type: :mailer do
  let(:member) { create(:member) }
  let(:unit) { member.unit }
  let(:zone) { Time.find_zone!("Pacific Time (US & Canada)") }
  let(:event) do
    create(:event, :published, :requires_rsvp, unit: unit,
      starts_at: zone.local(2030, 6, 7, 22), ends_at: zone.local(2030, 6, 9, 11))
  end

  before { unit.settings(:locale).update!(time_zone: zone.name) }

  it "gives a reminder's times in the unit's zone" do
    body = EventReminderMailer.with(recipient: member, event: event).event_reminder_notification.html_part.decoded

    expect(body).to include("10:00 PM", "11:00 AM")
    expect(body).not_to include("2:00 PM")
  end

  it "keeps a late event on its own day" do
    [RsvpNagMailer.with(recipient: member, event: event).rsvp_nag_notification,
      RsvpLastCallMailer.with(recipient: member, event: event).rsvp_last_call_notification].each do |mail|
      expect(mail.subject).to include("June 7")
    end
  end

  it "still writes mail that isn't about a unit" do
    expect(UserMailer.with(code: "123", email: "a@example.org").new_user_email.subject).to include("123")
  end
end
