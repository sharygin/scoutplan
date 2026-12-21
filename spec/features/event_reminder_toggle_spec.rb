# frozen_string_literal: true

require "rails_helper"

# #8: a Reminder switch on each event, starting at its category's default, under the unit's
# Event reminders master switch.
describe "per-event reminder switch", type: :feature do
  before do
    @member = FactoryBot.create(:member, :admin)
    @unit = @member.unit
    @quiet = FactoryBot.create(:event_category, unit: @unit, name: "Quiet", send_reminders: false)
    @loud = FactoryBot.create(:event_category, unit: @unit, name: "Loud", send_reminders: true)
    allow_any_instance_of(EventCategory).to receive(:show_weather?).and_return(false)
    login_as(@member.user, scope: :user)
  end

  def unit_reminders(on)
    @unit.settings(:communication).update!(event_reminders: on ? "true" : "false")
  end

  def switch
    find("#event_send_reminder", visible: :all)
  end

  describe "Event#sends_reminder?" do
    it "follows the category until the event makes its own choice" do
      event = FactoryBot.create(:event, :published, unit: @unit, event_category: @quiet)

      expect(event.send_reminder).to be_nil
      expect(event).not_to be_sends_reminder

      event.update!(send_reminder: true)
      expect(event).to be_sends_reminder

      event.update!(event_category: @loud, send_reminder: false)
      expect(event).not_to be_sends_reminder
    end

    it "gives an event that doesn't send a reminder no reminder time" do
      event = FactoryBot.create(:event, :published, unit: @unit, event_category: @loud, send_reminder: false)

      expect(event.reminder_run_time).to be_nil
    end
  end

  describe "the event form" do
    it "starts at the category's default and saves the event's choice" do
      unit_reminders(true)
      event = FactoryBot.create(:event, :draft, unit: @unit, event_category: @quiet)

      visit edit_unit_event_path(@unit, event)
      expect(switch).not_to be_checked
      expect(switch).not_to be_disabled
      expect(page).to have_content("Send a reminder before this event starts")
      expect(page).not_to have_content("(disabled by admin)")

      switch.check
      click_link_or_button "Save Changes"

      expect(event.reload.send_reminder).to be(true)
      expect(event).to be_sends_reminder
    end

    it "locks the switch off, keeping the event's choice, while the unit has reminders off" do
      unit_reminders(false)
      event = FactoryBot.create(:event, :draft, unit: @unit, event_category: @loud, send_reminder: true)

      visit edit_unit_event_path(@unit, event)
      expect(switch).to be_disabled
      expect(switch).not_to be_checked
      expect(page).to have_content("Send a reminder before this event starts (disabled by admin)")

      click_link_or_button "Save Changes"

      expect(event.reload.send_reminder).to be(true)
    end
  end
end
