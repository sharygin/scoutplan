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

      it "shows a newly chosen logo right away, and removes both when asked", js: true do
        visit "#{unit_settings_path(@unit)}/unit_profile"
        attach_file("unit[logo]", Rails.root.join("spec/fixtures/files/cover.png"), make_visible: true)
        expect(page).to have_css("form img[src^='blob:']")
        click_button I18n.t("settings.unit_profile.remove_logo")
        expect(page).to have_current_path(unit_settings_path(@unit))
        expect(@unit.reload.logo).not_to be_attached
      end

      it "shows a small copy in the sidebar, whatever the file is called", js: true do
        # not cover.png, which is damaged: browsers put up with it but it can't be resized
        @unit.logo.attach(io: File.open(Rails.root.join("app/assets/images/apple-touch-icon.png")), filename: "Troop's logo (1).png")
        visit unit_events_path(@unit)
        logo = find("nav img[src*='representations']")
        height = -> { page.evaluate_script("arguments[0].naturalHeight", logo) }
        Timeout.timeout(5) { sleep 0.1 until height.call.positive? }
        expect(height.call).to be <= 60
      end

      it "updates the sidebar once the unit profile is saved", js: true do
        visit "#{unit_settings_path(@unit)}/unit_profile"
        expect(page).to have_css("nav img")
        click_button I18n.t("settings.unit_profile.remove_logo")
        expect(page).to have_no_css("nav img")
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

      it "saves the last call switch" do
        visit unit_automated_messages_path(@member.unit)
        find("#settings_communication_rsvp_last_call", visible: false).click
        click_button I18n.t("settings.buttons.save")

        expect(Unit.find(@unit.id).rsvp_last_calls?).to be(false)
      end

      it "saves the RSVP confirmation switch, which starts off" do
        visit unit_automated_messages_path(@member.unit)
        expect(find("#settings_communication_rsvp_confirmation", visible: false)).not_to be_checked
        find("#settings_communication_rsvp_confirmation", visible: false).click
        click_button I18n.t("settings.buttons.save")

        expect(Unit.find(@unit.id).rsvp_confirmations?).to be(true)
      end

      it "saves the day and hour of the prompts" do
        visit unit_automated_messages_path(@member.unit)
        find("select[aria-label='Day to send: RSVP prompts']").select("Thursday")
        find("select[aria-label='Hour to send: RSVP prompts']").select("6 PM")
        click_button I18n.t("settings.buttons.save")

        communication = Unit.find(@unit.id).settings(:communication)
        expect([communication.rsvp_nag_day_of_week, communication.rsvp_nag_hour_of_day]).to eq(%w[Thursday 18])
      end

      it "lists what else is sent, with messages only where they are on" do
        visit unit_automated_messages_path(@member.unit)
        within("#also_sent") do
          expect(page).to have_text("Sign-in link")
          expect(page).not_to have_text("Someone writes one")
          expect(page).not_to have_css("input")
        end

        Flipper.enable(:messages)
        visit unit_automated_messages_path(@member.unit)
        within("#also_sent") { expect(page).to have_text("Policies sets who can send") }
      ensure
        Flipper.disable(:messages)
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
