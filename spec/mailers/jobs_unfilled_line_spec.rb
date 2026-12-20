# frozen_string_literal: true

require "rails_helper"

# The "Jobs not filled" line (#66, jobs from #4): on digest cards and in event reminders, for
# the event's organizers and for members with "Include RSVPs for all events" on.
RSpec.describe "Jobs not filled line", type: :mailer do
  let(:unit) { FactoryBot.create(:unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit) }
  let(:reader) { FactoryBot.create(:member, unit: unit) }
  let(:volunteer) { FactoryBot.create(:member, unit: unit) }
  let!(:sale) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, title: "Wreath Sale",
      starts_at: 3.days.from_now, ends_at: 3.days.from_now + 8.hours, rsvp_closes_at: 2.days.from_now)
  end
  let!(:driver) { sale.event_jobs.create!(name: "Driver", needed: 2) }
  let!(:cashier) { sale.event_jobs.create!(name: "Cashier", needed: 1) }

  before do
    sale.event_organizers.create!(unit_membership: organizer)
    sale.rsvps.create!(unit_membership: volunteer, respondent: volunteer, response: "accepted")
    driver.signups.create!(unit_membership: volunteer)
  end

  let(:line) { "Jobs not filled: 2 drivers (1 volunteered) and 1 cashier (0 volunteered)." }

  def digest(member)
    WeeklyDigestMailer.with(recipient: member, unit: unit).weekly_digest_notification
  end

  def reminder(member)
    EventReminderMailer.with(recipient: member, event: sale).event_reminder_notification
  end

  def texts(mail)
    [Nokogiri::HTML(mail.html_part.body.decoded).text.squish, mail.text_part.body.decoded]
  end

  describe "the weekly digest" do
    it "shows an organizer what's unfilled, in both parts" do
      html, text = texts(digest(organizer))

      expect(html).to include(line)
      expect(text).to include(line)
    end

    it "shows it to a member with the switch on, and not to anyone else" do
      expect(texts(digest(reader)).join).not_to include("Jobs not filled")

      reader.settings(:communication).update!(receives_all_rsvps: "true")
      expect(texts(digest(reader)).first).to include(line)
    end

    it "drops the line once every job is filled" do
      confirm = ->(job, count) do
        FactoryBot.create_list(:member, count, unit: unit).each do |m|
          sale.rsvps.create!(unit_membership: m, respondent: m, response: "accepted")
          job.signups.create!(unit_membership: m, confirmed_at: Time.current)
        end
      end
      confirm.(driver, 2)
      confirm.(cashier, 1)

      expect(texts(digest(organizer)).join).not_to include("Jobs not filled")
    end
  end

  describe "the event reminder" do
    it "shows an organizer what's unfilled, with the dashboard link, in both parts" do
      mail = reminder(organizer)
      html, text = texts(mail)

      expect(html).to include(line, "Confirm volunteers on the RSVP dashboard")
      expect(text).to include(line)
      mail.deliver_now
      expect(MagicLink.where(unit_membership: organizer).pluck(:path)).to include(a_string_ending_with("/schedule/#{sale.id}/dashboard"))
    end

    it "shows it to a member with the switch on, and not to anyone else" do
      expect(texts(reminder(volunteer)).join).not_to include("Jobs not filled")

      volunteer.settings(:communication).update!(receives_all_rsvps: "true")
      expect(texts(reminder(volunteer)).last).to include(line)
    end
  end
end
