# frozen_string_literal: true

require "rails_helper"

# The "RSVPs so far" table (#66): organizers see their events, members with the member sheet's
# "RSVPs for all events" switch on see every event.
RSpec.describe WeeklyDigestMailer, type: :mailer do
  let(:unit) { FactoryBot.create(:unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit) }
  let(:reader) { FactoryBot.create(:member, unit: unit) }

  def rsvp_event(title, starts_in: 3.days, **attrs)
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, title: title,
      starts_at: starts_in.from_now, ends_at: starts_in.from_now + 2.hours,
      rsvp_closes_at: starts_in.from_now - 1.day, **attrs)
  end

  def table_for(member)
    mail = described_class.with(recipient: member, unit: unit).weekly_digest_notification
    html = Nokogiri::HTML(mail.html_part.body.decoded)
    heading = html.at_xpath("//h2[text()='RSVPs so far']")
    heading&.ancestors("table")&.first
  end

  def all_rsvps!(member)
    member.settings(:communication).update!(receives_all_rsvps: "true")
  end

  let!(:campout) { rsvp_event("Spring Campout") }
  let!(:hike) { rsvp_event("Day Hike") }

  before { campout.event_organizers.create!(unit_membership: organizer) }

  it "shows an organizer their own events, with the counts" do
    youth = FactoryBot.create(:member, unit: unit, member_type: "youth")
    campout.rsvps.create!(unit_membership: organizer, response: "accepted", respondent: organizer)
    campout.rsvps.create!(unit_membership: youth, response: "accepted", respondent: organizer)
    campout.rsvps.create!(unit_membership: reader, response: "declined", respondent: reader)

    table = table_for(organizer)

    expect(table.text).to include("Spring Campout")
    expect(table.text).not_to include("Day Hike")
    row = table.css("tr").find { |tr| tr.css("tr").empty? && tr.text.include?("Spring Campout") }
    # adults going, youth going, not going, no reply
    expect(row.css("td")[1..].map { |td| td.text.strip }.first(3)).to eq(%w[1 1 1])
    token = row.at_css("a")["href"].split("/").last
    expect(MagicLink.find_by(token: token).path).to include("/schedule/#{campout.id}/dashboard")
  end

  it "shows every event to a member with the switch on" do
    all_rsvps!(reader)

    expect(table_for(reader).text).to include("Spring Campout", "Day Hike")
  end

  it "leaves the table out for a member who organizes nothing and hasn't switched it on" do
    expect(table_for(reader)).to be_nil
  end

  it "leaves out events that don't take RSVPs" do
    all_rsvps!(reader)
    FactoryBot.create(:event, :published, unit: unit, title: "Court of Honor", requires_rsvp: false,
      starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)

    expect(table_for(reader).text).not_to include("Court of Honor")
  end

  it "leaves out an event once it has started" do
    all_rsvps!(reader)
    campout.update_columns(starts_at: 1.hour.ago)

    expect(table_for(reader).text).not_to include("Spring Campout")
  end

  it "leaves out events beyond the digest's horizon" do
    all_rsvps!(reader)
    rsvp_event("Summer Camp", starts_in: (unit.digest_horizon_days + 10).days)

    expect(table_for(reader).text).not_to include("Summer Camp")
  end

  it "leaves out an event the member isn't allowed to see" do
    all_rsvps!(reader)
    hike.update!(tag_list: ["Venturing"])

    expect(table_for(reader).text).not_to include("Day Hike")
  end

  it "lists the events in the plain-text email too" do
    mail = described_class.with(recipient: organizer, unit: unit).weekly_digest_notification

    expect(mail.text_part.body.decoded).to include("RSVPS SO FAR")
      .and include("Spring Campout")
      .and include("adults going")
  end
end
