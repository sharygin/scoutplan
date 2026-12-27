# frozen_string_literal: true

require "rails_helper"

# The event card shared by the automated messages (#75, #22): mailer_components/_event_card
RSpec.describe "Event card in emails", type: :mailer do
  let(:unit) { FactoryBot.create(:unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit) }
  let(:parent) { FactoryBot.create(:member, unit: unit) }
  let(:youth) { FactoryBot.create(:member, :youth, unit: unit) }
  let!(:sale) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, title: "Wreath Sale",
      starts_at: 3.days.from_now, ends_at: 3.days.from_now + 8.hours, rsvp_closes_at: 2.days.from_now)
  end

  before do
    youth.parent_relationships.create!(parent_unit_membership: parent)
    parent.reload
    sale.event_organizers.create!(unit_membership: organizer)
  end

  def answer(member, response = "accepted")
    sale.rsvps.create!(unit_membership: member, respondent: parent, response: response)
  end

  def digest(member)
    WeeklyDigestMailer.with(recipient: member, unit: unit).weekly_digest_notification
  end

  def reminder(member)
    EventReminderMailer.with(recipient: member, event: Event.find(sale.id)).event_reminder_notification
  end

  def nag(member)
    RsvpNagMailer.with(recipient: member, event: Event.find(sale.id)).rsvp_nag_notification
  end

  def html(mail)
    Nokogiri::HTML(mail.html_part.body.decoded).text.squish
  end

  def text(mail)
    mail.text_part.body.decoded
  end

  describe "the button" do
    it "asks for an answer, then to finish once some have answered, then offers a change" do
      expect(html(nag(parent))).to include("Respond Now")

      answer(parent)
      expect(html(nag(parent))).to include("Finish", "We still need an answer for #{youth.first_name}.")
      expect(text(nag(parent))).to include("Finish your RSVP: ")

      answer(youth, "declined")
      expect(html(nag(parent))).to include("Change")
      expect(html(nag(parent))).not_to include("We still need an answer")
    end

    it "says when RSVPs close, and in how many days" do
      closes = sale.rsvp_closes_at.in_time_zone(unit.time_zone).strftime("%b %-d")

      expect(html(nag(parent))).to include("Closes #{closes} (2 days)")
      expect(text(nag(parent))).to include("Closes #{closes} (2 days)")
    end
  end

  describe "each family member's answer" do
    let(:marks) { ["✓ #{parent.display_first_name}", "? #{youth.display_first_name}"] }

    it "is a mark beside the name, on one line, in both parts" do
      answer(parent)

      [digest(parent), reminder(parent)].each do |mail|
        expect(html(mail)).to include(marks.join(" "))
        expect(html(mail)).not_to include("No response")
        expect(text(mail)).to include(marks.join("   "))
      end
    end

    it "is left out of the weekly newsletter until somebody has answered" do
      expect(html(digest(parent)) + text(digest(parent))).not_to include(marks.last)
      expect(html(nag(parent))).to include(marks.last)
    end
  end

  describe "the organizers' row" do
    before do
      answer(parent)
      driver = sale.event_jobs.create!(name: "Driver", needed: 2)
      sale.event_jobs.create!(name: "Cashier", needed: 1)
      driver.signups.create!(unit_membership: parent)
    end

    let(:row) { "1 going · 0 declined · 2 pending · still needed: 2 drivers (1 volunteered) and 1 cashier · Dashboard" }

    it "gives the event's organizers the counts, unfilled jobs and dashboard" do
      [digest(organizer), reminder(organizer)].each do |mail|
        expect(html(mail)).to include("Organizer · #{row}")
        expect(text(mail)).to include("Organizer: #{row.delete_suffix(" · Dashboard")}", "Dashboard: ")
      end
      expect(MagicLink.where(unit_membership: organizer).pluck(:path)).to include(a_string_ending_with("/schedule/#{sale.id}/dashboard"))
    end

    it "gives the counts, without a dashboard they can't open, to members who follow every event's RSVPs" do
      parent.settings(:communication).update!(receives_all_rsvps: "true")

      [digest(parent), reminder(parent)].each do |mail|
        expect(html(mail)).to include(row.delete_suffix(" · Dashboard"))
        expect(html(mail) + text(mail)).not_to match(/Organizer|Dashboard/)
      end
    end

    it "gives admins and unit organizers who follow every event's RSVPs the dashboard too" do
      %w[admin event_organizer].each do |role|
        follower = FactoryBot.create(:member, unit: unit, role: role)
        follower.settings(:communication).update!(receives_all_rsvps: "true")

        [digest(follower), reminder(follower)].each do |mail|
          expect(html(mail)).to match(/still needed: [^·]+ · Dashboard/)
          expect(text(mail)).to include("Dashboard: ")
        end
      end
    end

    it "is left out for everyone else" do
      [digest(parent), reminder(parent)].each { |mail| expect(html(mail) + text(mail)).not_to match(/Organizer|Dashboard|going ·/) }
    end
  end

  it "keeps logos, attachments and medical forms out" do
    sale.update!(medical_forms_required: true, ends_at: sale.starts_at + 2.days)

    expect(reminder(parent).attachments).to be_empty
    expect(reminder(parent).html_part.body.decoded).not_to include("<img")
    expect(html(reminder(parent))).not_to match(/med(ical)? forms/i)
  end

  it "gives times in the unit's zone even if the event was loaded in another" do
    unit.settings(:locale).update!(time_zone: "Pacific Time (US & Canada)")
    event = Time.use_zone("UTC") { Event.find(sale.id).tap(&:starts_at) }
    expected = sale.starts_at.in_time_zone("Pacific Time (US & Canada)")

    expect(MailEventCard.new(event, parent).starts_at.strftime("%H:%M %Z")).to eq(expected.strftime("%H:%M %Z"))
  end
end
