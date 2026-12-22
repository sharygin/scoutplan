# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Hiding declined events from the calendar feed", type: :request do
  let(:member) { create(:unit_membership, member_type: "adult", ical_suppress_declined: true) }
  let(:unit) { member.unit }

  def event(title, starts_at)
    create(:event, :published, :requires_rsvp, unit: unit, title: title, starts_at: starts_at, ends_at: starts_at + 2.hours)
  end

  def feed
    get calendar_feed_unit_events_path(unit, member.token)
    response.body
  end

  it "decides each event by its own RSVPs" do
    hike = event("Hike", 10.days.from_now)
    campout = event("Campout", 11.days.from_now)
    hike.rsvps.create!(unit_membership: member, respondent: member, response: :declined)
    campout.rsvps.create!(unit_membership: member, respondent: member, response: :accepted)

    expect(feed).to include("Campout")
    expect(feed).not_to include("Hike")
  end

  it "keeps an event a youth hopes to attend, until everyone has declined" do
    youth = create(:unit_membership, unit: unit, member_type: "youth", allow_youth_rsvps: true)
    member.child_relationships.create!(child_unit_membership: youth)
    unit.update!(allow_youth_rsvps: true)
    hike = event("Hike", 10.days.from_now)
    hike.update!(allow_youth_rsvps: true)
    hike.rsvps.create!(unit_membership: member, respondent: member, response: :declined)
    rsvp = hike.rsvps.create!(unit_membership: youth, respondent: youth, response: :accepted_pending)

    expect(feed).to include("Hike")
    rsvp.update!(response: :declined_pending)
    expect(feed).not_to include("Hike")
  end
end
