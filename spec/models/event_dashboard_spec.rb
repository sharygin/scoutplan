# frozen_string_literal: true

require "rails_helper"

RSpec.describe EventDashboard, type: :model do
  let(:unit) { FactoryBot.create(:unit) }
  let(:event) { FactoryBot.create(:event, :requires_rsvp, unit: unit) }
  let(:dashboard) { described_class.new(event) }
  let(:organizer) { FactoryBot.create(:member, :admin, unit: unit) }

  def going(kind, count, status: :active)
    Array.new(count) do
      member = FactoryBot.create(:member, kind, unit: unit, status: status)
      event.rsvps.create!(unit_membership: member, respondent: organizer, response: :accepted)
      member
    end
  end

  describe "#warnings" do
    it "has none when every number is met" do
      event.update!(min_headcount_youth: 2, min_headcount_adult: 2)
      going(:adult, 2)
      going(:youth, 2)

      expect(dashboard.warnings).to be_empty
    end

    it "asks for two active adults at any event" do
      going(:adult, 1)
      going(:adult, 1, status: :registered)

      expect(dashboard.warnings).to eq(adults: [:safe_adults, 2])
    end

    it "gives the event's own minimums" do
      event.update!(min_headcount_youth: 3, min_headcount_adult: 4)
      going(:adult, 2)
      going(:youth, 1)

      expect(dashboard.warnings).to eq(youth: [:minimum, 3], adults: [:minimum, 4])
    end

    it "keeps to two adults when the event asks for fewer" do
      event.update!(min_headcount_adult: 1)

      expect(dashboard.warnings).to eq(adults: [:safe_adults, 2])
    end

    it "warns past the limit, not at it" do
      event.update!(max_total_attendees: 2)
      going(:adult, 2)
      expect(described_class.new(event).warnings).to be_empty

      going(:youth, 1)
      expect(described_class.new(event).warnings).to eq(total: [:maximum, 2])
    end
  end

  describe "#job_places" do
    it "counts confirmed people, no more than each job needs" do
      driver = event.event_jobs.create!(name: "Driver", needed: 1)
      event.event_jobs.create!(name: "Cook", needed: 2)
      going(:adult, 2).each { |member| driver.signups.create!(unit_membership: member, confirmed_at: Time.current) }

      expect(dashboard.job_places).to eq([1, 3])
    end
  end
end
