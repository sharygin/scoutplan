# frozen_string_literal: true

require "rails_helper"

describe EventJob do
  let(:event) { FactoryBot.create(:event, :published) }

  it "phrases what's still needed for a sentence" do
    expect(described_class.new(name: "Driver", needed: 2).remaining_phrase).to eq("2 drivers")
    expect(described_class.new(name: "Cashier", needed: 1).remaining_phrase).to eq("1 cashier")
    expect(described_class.new(name: "EMT", needed: 2).remaining_phrase).to eq("2 EMTs")
  end

  it "offers itself by audience" do
    adult = FactoryBot.build(:member, member_type: "adult")
    youth = FactoryBot.build(:member, member_type: "youth")

    expect(described_class.new(audience: "anyone").open_to?(youth)).to be true
    expect(described_class.new(audience: "adults").open_to?(youth)).to be false
    expect(described_class.new(audience: "youth").open_to?(youth)).to be true
    expect(described_class.new(audience: "youth").open_to?(adult)).to be false
  end

  it "counts only confirmed people toward what's needed" do
    job = event.event_jobs.create!(name: "Driver", needed: 2)
    a, b = FactoryBot.create_list(:member, 2, unit: event.unit)
    [a, b].each { |m| event.rsvps.create!(unit_membership: m, respondent: m, response: "accepted") }
    job.signups.create!(unit_membership: a, confirmed_at: Time.current)
    job.signups.create!(unit_membership: b)

    job.reload
    expect([job.confirmed_count, job.volunteered_count, job.remaining, job.filled?]).to eq([1, 1, 1, false])
  end

  it "won't sign up someone who isn't going" do
    job = event.event_jobs.create!(name: "Driver")
    member = FactoryBot.create(:member, unit: event.unit)

    expect(job.signups.create(unit_membership: member)).not_to be_persisted
  end
end
