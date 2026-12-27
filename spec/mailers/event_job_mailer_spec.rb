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
    expect(mail.html_part.body.to_s).to include("has confirmed you as <b>Driver</b> for this event")
    expect(mail.text_part.body.to_s).to include("has confirmed you as Driver for this event")
  end

  it "tells a member they are no longer needed" do
    event = FactoryBot.create(:event, :published, title: "Wreath Sale", starts_at: 5.days.from_now, ends_at: 5.days.from_now + 2.hours)
    member = FactoryBot.create(:member, unit: event.unit)

    mail = described_class.with(event: event, job_names: %w[Driver Cashier], recipient: member).release_email

    expect(mail.to).to eq([member.email])
    expect(mail.subject).to eq("[#{event.unit.name}] You're no longer needed as Driver and Cashier for Wreath Sale")
    expect(mail.html_part.body.to_s).to include("no longer needed as <b>Driver and Cashier</b> for this event")
    expect(mail.text_part.body.to_s).to include("no longer needed as Driver and Cashier for this event", "Wreath Sale")
  end
end
