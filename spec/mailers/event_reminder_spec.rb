require "rails_helper"

RSpec.describe EventReminderMailer, type: :mailer do
  before do
    @member = FactoryBot.create(:member)
    @unit = @member.unit
    @other_member = FactoryBot.create(:member, unit: @unit)
    @event = FactoryBot.create(:event, :requires_rsvp, :published, unit: @unit, starts_at: 3.hours.from_now)
    @organizer = @event.event_organizers.create(unit_membership: @member, assigned_by: @other_member)
  end

  describe "event_reminder_notification" do
    it "works" do
      skip

      mail = EventReminderMailer.with(recipient: @member, event: @event).event_reminder_notification
      expect(mail.body.encoded).to include(@event.title)
      expect(mail.body.encoded).to include("today")
      expect { mail.deliver_now }.not_to raise_error
    end

    it "links to its own event's RSVP panel, not the unit's first event" do
      other_event = FactoryBot.create(:event, :published, unit: @unit, starts_at: 1.week.ago)
      mail = EventReminderMailer.with(recipient: @member, event: @event).event_reminder_notification
      mail.deliver_now
      paths = MagicLink.where(unit_membership: @member).pluck(:path)
      expect(paths).to include(a_string_ending_with("/u/#{@unit.to_param}/schedule/#{@event.to_param}?variation=rsvp"))
      expect(paths).not_to include(a_string_matching(%r{/schedule/#{other_event.to_param}(\?|$)}))
    end
  end
end
