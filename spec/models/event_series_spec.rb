require "rails_helper"

RSpec.describe EventSeries, type: :model do
  describe "create" do
    it "creates a series of events with an end date" do
      event = FactoryBot.create(:event)
      expect { EventSeries.create_with(event, repeats_until: 12.weeks.from_now) }.to change { Event.count }.by(10)
      expect Event.last != event
      expect Event.last.title == event.title
      expect Event.last.token != event.token
    end

    it "creates a series of events with repeat count" do
      event = FactoryBot.create(:event)
      expect { EventSeries.create_with(event, repeat_count: 5) }.to change { Event.count }.by(5)
    end

    it "closes each event's RSVPs as long before it as the first one's" do
      event = FactoryBot.create(:event, starts_at: 10.days.from_now, ends_at: 10.days.from_now + 1.hour,
        rsvp_closes_at: 8.days.from_now)
      EventSeries.create_with(event, repeat_count: 2)

      closing_days = event.unit.events.where(series_parent: event).order(:starts_at).map { |e| e.rsvp_closes_at.to_date }
      expect(closing_days).to eq([event.rsvp_closes_at.to_date + 7, event.rsvp_closes_at.to_date + 14])
    end

    it "duplicates event locations" do
      event = FactoryBot.create(:event)
      expect(event.event_locations.count).to eq(1)
      expect { EventSeries.create_with(event, repeats_until: 12.weeks.from_now) }.to change {
        EventLocation.count
      }.by(10)
    end
  end
end
