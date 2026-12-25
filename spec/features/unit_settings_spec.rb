# frozen_string_literal: true

require "rails_helper"

# rubocop:disable Metrics/BlockLength
describe "unit settings", type: :feature do
  describe "as a non-admin" do
    before do
      User.destroy_all
      @member = FactoryBot.create(:member, :non_admin)
      @unit = @member.unit
      login_as @member.user
    end

    it "does not have a Unit Settings link" do
      visit unit_events_path(@member.unit)
      expect(page).not_to have_link("Unit Settings", visible: false)
    end

    it "prevents Unit Settings page navigation" do
      path = unit_settings_path(@unit)
      visit path
      expect(page).not_to have_current_path(path)
    end

    it "prevents Unit Policy page navigation" do
      path = unit_setting_path(@unit, category: "policy")
      visit path
      expect(page).not_to have_current_path(path)
    end
  end

  describe "as an admin" do
    before do
      User.destroy_all
      @member = FactoryBot.create(:member, :admin)
      @unit = @member.unit
      login_as @member.user
    end

    it "has a Unit Settings link" do
      visit unit_events_path(@member.unit)
      expect(page).to have_link("Unit Settings", visible: false)
    end

    it "visits the unit settings page" do
      path = unit_settings_path(@member.unit) + "/unit_profile"
      visit path
      expect(page).to have_current_path(path)
      click_button I18n.t("settings.unit_profile.submit")
      expect(page).to have_current_path(unit_settings_path(@member.unit))
    end

    describe "unit logo" do
      before do
        @unit.logo.attach(io: File.open(Rails.root.join("spec/fixtures/files/cover.png")), filename: "cover.png")
      end

      it "removes the logo" do
        visit "#{unit_settings_path(@unit)}/unit_profile"
        click_button I18n.t("settings.unit_profile.remove_logo")
        expect(page).to have_current_path(unit_settings_path(@unit))
        expect(@unit.reload.logo).not_to be_attached
      end

      it "offers no Remove button without a logo" do
        @unit.logo.purge
        visit "#{unit_settings_path(@unit)}/unit_profile"
        expect(page).not_to have_button(I18n.t("settings.unit_profile.remove_logo"))
      end

      it "shows the logo in its own colours, even in dark mode" do
        visit "#{unit_settings_path(@unit)}/unit_profile"
        expect(page).to have_css("img[src*='cover.png']")
        expect(page).not_to have_css("img.dark\\:invert")
      end
    end

    it "visits the communication settings page" do
      path = unit_automated_messages_path(@member.unit, category: "communications")
      visit path
      expect(page).to have_current_path(path)
    end

    describe "communication settings" do
      before do
        @unit.settings(:communication).event_reminders = false
        @unit.settings(:communication).rsvp_nag = false
        @unit.settings(:communication).digest = false
        @unit.save
        @unit.reload
      end

      it "saves event reminder settings" do
        expect(@unit.settings(:communication).event_reminders).to be_falsey
        expect(@unit.tasks.count).to eq(0)

        visit unit_automated_messages_path(@member.unit, category: "communications")
        page.find("#settings_communication_event_reminders", visible: false).click
        click_button I18n.t("settings.buttons.save")

        @unit.reload
        expect(@unit.settings(:communication).event_reminders).to be_truthy
      end

      it "saves rsvp nag settings" do
        expect(@unit.settings(:communication).rsvp_nag).to be_falsey

        visit unit_automated_messages_path(@member.unit, category: "communications")
        page.find("#settings_communication_rsvp_nag", visible: false).click
        click_button I18n.t("settings.buttons.save")

        @unit.reload
        expect(@unit.settings(:communication).rsvp_nag).to be_truthy
      end

      it "saves the last call switch, inside the RSVP prompts box" do
        visit unit_automated_messages_path(@member.unit)
        within("article", text: "RSVP prompts") { find("#settings_communication_rsvp_last_call", visible: false).click }
        click_button I18n.t("settings.buttons.save")

        expect(Unit.find(@unit.id).rsvp_last_calls?).to be(false)
      end

      it "saves digest settings" do
        expect(@unit.settings(:communication).digest).to be_falsey
        expect(@unit.tasks.count).to eq(0)

        visit unit_automated_messages_path(@member.unit, category: "communications")
        page.find("#settings_communication_digest", visible: false).click
        click_button I18n.t("settings.buttons.save")

        @unit.reload
        expect(@unit.settings(:communication).digest).to be_truthy
      end

      it "saves how far ahead the digest looks and how many events it lists" do
        visit unit_automated_messages_path(@member.unit)
        select "45 days", from: "settings_communication_digest_horizon_days", visible: false
        select "10 events", from: "settings_communication_digest_max_events", visible: false
        click_button I18n.t("settings.buttons.save")

        @unit.reload
        expect(@unit.digest_horizon_days).to eq(45)
        expect(@unit.digest_max_events).to eq(10)
      end

      it "saves all the settings" do
        expect(@unit.settings(:communication).digest).to be_falsey
        expect(@unit.tasks.count).to eq(0)

        visit unit_automated_messages_path(@member.unit)
        page.find("#settings_communication_event_reminders", visible: false).click
        page.find("#settings_communication_rsvp_nag", visible: false).click
        # page.find("#settings_communication_digest", visible: false).click
        click_button I18n.t("settings.buttons.save")

        @unit.reload
        expect(@unit.settings(:communication).digest).to be_truthy
      end
    end
  end
end
# rubocop:enable Metrics/BlockLength
