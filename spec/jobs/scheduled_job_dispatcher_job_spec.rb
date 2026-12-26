require "rails_helper"

RSpec.describe ScheduledJobDispatcherJob, type: :job do
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  let(:unit) { FactoryBot.create(:unit) }
  let(:starts_at) { 40.days.from_now.change(hour: 18) }

  def create_event(**attributes)
    times = {starts_at: starts_at, ends_at: starts_at + 2.hours}
    FactoryBot.create(:event, :published, unit: unit, requires_rsvp: true, **times, **attributes)
  end

  def last_calls_scheduled(at:)
    clear_enqueued_jobs
    travel_to(at) { described_class.new.perform }
    enqueued_jobs.select { |job| job["job_class"] == "RsvpLastCallJob" }
  end

  [0, 1, 3, 4, 7, 21].each do |days|
    it "schedules a last call when RSVPs close #{days} days before the event" do
      event = create_event(rsvp_closes_at: starts_at - days.days)
      jobs = last_calls_scheduled(at: event.last_call_run_time - 6.hours)

      expect(jobs.map { |job| job["arguments"].first }).to eq([event.id])
      expect(Time.zone.at(jobs.first[:at])).to be_within(1.second).of(event.last_call_run_time)
    end
  end

  it "schedules a last call before the start when there is no closing day" do
    event = create_event(rsvp_closes_at: nil)
    expect(last_calls_scheduled(at: event.last_call_run_time - 6.hours).size).to eq(1)
  end

  it "schedules nothing when the last call is still days away, or already past" do
    event = create_event(rsvp_closes_at: starts_at - 7.days)
    expect(last_calls_scheduled(at: event.last_call_run_time - 4.days)).to be_empty
    expect(last_calls_scheduled(at: event.last_call_run_time + 1.day)).to be_empty
  end
end
