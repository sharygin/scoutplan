# frozen_string_literal: true

require "rails_helper"

# The "RSVPs so far" line on digest event cards (#66): organizers see it on their events,
# members with the member sheet's "RSVPs for all events" switch on see it on every event.
RSpec.describe WeeklyDigestMailer, type: :mailer do
  let(:unit) { FactoryBot.create(:unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit) }
  let(:reader) { FactoryBot.create(:member, unit: unit) }

  def rsvp_event(title, starts_in: 3.days, **attrs)
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, title: title,
      starts_at: starts_in.from_now, ends_at: starts_in.from_now + 2.hours,
      rsvp_closes_at: starts_in.from_now - 1.day, **attrs)
  end

  def html_for(member)
    mail = described_class.with(recipient: member, unit: unit).weekly_digest_notification
    Nokogiri::HTML(mail.html_part.body.decoded)
  end

  # The text of +title+'s card, or nil if the digest doesn't list it
  def card(member, title)
    html_for(member).css("td").find { |td| td.css("td").empty? && td.text.include?(title) }
  end

  def rsvp_line?(member, title)
    card(member, title).text.include?("RSVPs so far")
  end

  def all_rsvps!(member)
    member.settings(:communication).update!(receives_all_rsvps: "true")
  end

  let!(:campout) { rsvp_event("Spring Campout") }
  let!(:hike) { rsvp_event("Day Hike") }

  before { campout.event_organizers.create!(unit_membership: organizer) }

  it "shows an organizer the counts on their own events, with a dashboard link" do
    youth = FactoryBot.create(:member, unit: unit, member_type: "youth")
    campout.rsvps.create!(unit_membership: organizer, response: "accepted", respondent: organizer)
    campout.rsvps.create!(unit_membership: youth, response: "accepted", respondent: organizer)
    campout.rsvps.create!(unit_membership: reader, response: "declined", respondent: reader)

    campout_card = card(organizer, "Spring Campout")

    # Non-breaking spaces keep each count with its label when the line wraps
    expect(campout_card.text.tr("\u00a0", " ")).to include("RSVPs so far: 1 adult, 1 youth going · 1 not going · 0 no reply")
    link = campout_card.css("a").find { |a| a.text == "RSVP dashboard" }
    token = link["href"].split("/").last
    expect(MagicLink.find_by(token: token).path).to include("/schedule/#{campout.id}/dashboard")
    expect(rsvp_line?(organizer, "Day Hike")).to be(false)
  end

  it "shows every event's counts to a member with the switch on" do
    all_rsvps!(reader)

    expect(rsvp_line?(reader, "Spring Campout")).to be(true)
    expect(rsvp_line?(reader, "Day Hike")).to be(true)
  end

  it "shows no counts to a member who organizes nothing and hasn't switched it on" do
    expect(html_for(reader).text).not_to include("RSVPs so far", "RSVP dashboard")
  end

  it "shows no counts on events that don't take RSVPs" do
    all_rsvps!(reader)
    FactoryBot.create(:event, :published, unit: unit, title: "Court of Honor", requires_rsvp: false,
      starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)

    expect(rsvp_line?(reader, "Court of Honor")).to be(false)
  end

  it "only counts events the member is allowed to see" do
    all_rsvps!(reader)
    hike.update!(tag_list: ["Venturing"])

    expect(unit.digest_rsvp_event_ids_for(reader)).to contain_exactly(campout.id)
  end

  it "lists the events in the plain-text email too" do
    mail = described_class.with(recipient: organizer, unit: unit).weekly_digest_notification

    expect(mail.text_part.body.decoded).to include("* Spring Campout")
      .and include("RSVPs so far: 0\u00a0adults")
  end
end
