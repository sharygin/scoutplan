# frozen_string_literal: true

require "rails_helper"

describe EventJobMailer do
  it "tells someone they're confirmed for a job, and by whom" do
    event = FactoryBot.create(:event, :published, title: "Wreath Sale")
    member = FactoryBot.create(:member, unit: event.unit)
    organizer = FactoryBot.create(:member, :admin, unit: event.unit)
    event.rsvps.create!(unit_membership: member, respondent: member, response: "accepted")
    signup = event.event_jobs.create!(name: "Driver").signups.create!(unit_membership: member,
      confirmed_at: Time.current, confirmed_by: organizer)

    mail = described_class.with(event_job_signup: signup, recipient: member).confirmation_email

    expect(mail.to).to eq([member.email])
    expect(mail.subject).to eq("[#{event.unit.name}] You're on as Driver for Wreath Sale")
    expect(mail.html_part.body.to_s).to include("has confirmed you as <b>Driver</b> for <b>Wreath Sale</b>")
    expect(mail.text_part.body.to_s).to include("has confirmed you as Driver for Wreath Sale")
  end
end
