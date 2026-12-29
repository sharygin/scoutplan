# frozen_string_literal: true

require "rails_helper"
require "support/event_plan_helpers"

# Jobs for one of an event's time slots (#101): on the event form, the dashboard, the RSVP panel, the
# event page and the events of a series
describe "jobs for time slots", type: :request do
  include ActiveJob::TestHelper
  include EventPlanHelpers

  def as(member)
    login_as(member.user, scope: :user) # Warden's login_as lasts one request
  end

  def save_event(on: event, **params)
    as(jo)
    patch unit_event_path(unit, on), params: params
    expect(response).to have_http_status(:redirect)
  end

  def html
    Nokogiri::HTML(response.body)
  end

  def jobs(of = event)
    EventJob.where(event: of).map(&:label)
  end

  describe "saving the event form" do
    it "adds a time slot and its jobs together" do
      morning
      save_event(event: {event_shifts_attributes: {"0" => {id: morning.id, key: morning.id, name: "Morning"}, "9" => {key: "new9", name: "Evening"}},
                         event_jobs_attributes: {"0" => {shift_key: "new9", name: "Cashier", needed: "2"}, "1" => {shift_key: morning.id, name: "Cashier", needed: "1"}, "2" => {shift_key: "", name: "Driver", needed: "1"}}})

      expect(jobs).to contain_exactly("Cashier (Evening)", "Cashier (Morning)", "Driver")
    end

    it "keeps a job that moves off a time slot as that is removed, with its people" do
      afternoon
      going(pat, morning, afternoon)
      cashier = job("Cashier", morning, confirmed: pat)
      save_event(event: {event_shifts_attributes: {"0" => {id: morning.id, _destroy: "1"}}, event_jobs_attributes: {"0" => {id: cashier.id, shift_key: afternoon.id}}},
        shift_cancellation: {notify: "0"})

      expect(plan(pat)).to eq("Afternoon (Cashier)")
    end

    it "sends the note, unless the box is unticked" do
      going(pat, morning, afternoon)
      cancel = {event: {event_shifts_attributes: {"0" => {id: morning.id, _destroy: "1"}}}}
      expect { save_event(**cancel, shift_cancellation: {notify: "1", note: "Rain"}) }.to change(EventShiftCancellationNotifier, :count).by(1)
      expect(EventShiftCancellationNotifier.last.params[:note]).to eq("Rain")

      event.event_shifts.create!(name: "Evening")
      expect { save_event(event: {event_shifts_attributes: {"0" => {id: afternoon.id, _destroy: "1"}}}, shift_cancellation: {notify: "0"}) }.not_to change(Noticed::Event, :count)
      expect(event.rsvps.reload).to be_empty
    end

    it "shows a job in several time slots as one, and one that differs on its own" do
      job("Cashier", morning)
      job("Cashier", afternoon)
      job("Greeter", morning)
      job("Greeter", afternoon, needed: 2)
      job("Driver")
      as(jo)
      get edit_unit_event_path(unit, event)

      expect(html.css("ul[data-event-jobs-target=list] > li").map { |item| item.at_css("button").text.squish })
        .to eq(["Cashier · 1 Morning, Afternoon", "Greeter · 1 Morning", "Greeter · 2 Afternoon", "Driver · 1"])
    end
  end

  describe "in a series" do
    it "carries time slots, their jobs and what that means for people over to the other events" do
      morning
      afternoon
      job("Cashier", morning)
      job("Greeter", afternoon)
      save_event(event: {repeats: "yes", repeats_until: (event.starts_at + 1.week).to_date.to_s})
      other = event.reload.series.where.not(id: event.id).first
      expect(jobs(other)).to eq(jobs)
      expect(other.event_jobs.map { |job| job.event_shift.event }).to all(eq(other))

      own_morning = other.event_shifts.find_by(name: "Morning")
      other.rsvps.create!(unit_membership: pat, respondent: pat, response: "accepted", event_shift_ids: [own_morning.id])
      other.event_jobs.first.signups.create!(unit_membership: pat, confirmed_at: Time.current, confirmed_by: jo)
      save_event(series_scope: "later", event: {event_shifts_attributes: {"0" => {id: morning.id, _destroy: "1"}, "8" => {key: "new8", name: "Evening"}},
                                                event_jobs_attributes: {"0" => {shift_key: "new8", name: "Cook", needed: "1"}}})

      expect(jobs(other)).to eq(["Greeter (Afternoon)", "Cook (Evening)"])
      expect(other.rsvps.reload).to be_empty
      expect(EventShiftCancellationNotifier.last.params[:event]).to eq(other)
    end
  end

  describe "the dashboard" do
    before do
      going(pat, morning)
      going(dana, morning, afternoon)
      job("Driver", confirmed: dana)
      job("Cashier", morning, confirmed: dana)
      job("Cashier", afternoon)
      job("Greeter", morning, volunteered: pat)
      as(jo)
    end

    it "lists the jobs by time slot, with those going to it to assign" do
      get dashboard_unit_event_path(unit, event)
      section = html.at_css("#event_jobs_dashboard")
      candidates = ->(label) { section.css("fieldset").select { |list| list.text.include?(label) }.map { |list| list.css("label").map { |person| person.text.squish } } }

      expect(section.css("h4").map { |heading| heading.text.strip }).to eq(["Whole event", "Morning", "Afternoon"])
      expect(section.css("h5").map(&:text)).to eq(%w[Driver Cashier Greeter Cashier])
      expect(candidates.call("Going to Afternoon")).to eq([["Dana Smith already on Driver"]])
    end

    it "keeps to those there for the job when saving" do
      cashier = event.event_jobs.find_by(name: "Cashier", event_shift: afternoon)
      post dashboard_changes_unit_event_path(unit, event, format: :turbo_stream), params: {notify: "1", jobs: {cashier.id => {pat.id => "confirmed", dana.id => "confirmed"}}}

      expect(cashier.signups.reload.map(&:unit_membership)).to eq([dana])
    end

    it "sends one email about several jobs" do
      driver, morning_cashier, afternoon_cashier = event.event_jobs.reject { |job| job.name == "Greeter" }
      told = emails do
        post dashboard_changes_unit_event_path(unit, event, format: :turbo_stream), params: {notify: "1",
                                                                                             jobs: {driver.id => {dana.id => "volunteered"}, morning_cashier.id => {dana.id => "volunteered"}, afternoon_cashier.id => {dana.id => "confirmed"}}}
      end

      expect(told.size).to eq(1)
      expect(told.first.last).to include("you're now on as Cashier (Afternoon), and no longer needed as Driver and Cashier (Morning)")
      # they are still volunteers for those, which would read as a contradiction
      expect(ActionMailer::Base.deliveries.last.text_part.body.decoded).to include("✓ Dana: Morning, Afternoon (Cashier)")
      expect(plan(dana)).to eq("Morning (Cashier, volunteered), Afternoon (Cashier) · Driver, volunteered")
    end
  end

  describe "answering" do
    before do
      going(dana, morning, afternoon)
      going(sam, afternoon, by: sam)
      job("Cashier", morning, confirmed: dana)
      job("Greeter", afternoon, needed: 2, volunteered: dana)
      job("Driver")
    end

    def answer(member, *shifts, by:, jobs: [])
      as(by)
      post unit_event_family_rsvps_path(unit, event, format: :turbo_stream),
        params: {unit_memberships: {member.id.to_s => {response: "accepted", event_shift_ids: shifts.map { |shift| shift.id.to_s }}},
                 event_jobs: {member.id.to_s => ["", *jobs.map { |job| job.id.to_s }]}}
      expect(response).to have_http_status(:ok)
    end

    it "offers the jobs of the time slots picked, and warns about leaving a confirmed one" do
      as(dana)
      get new_unit_event_family_rsvp_path(unit, event)
      dana_jobs, sam_jobs = html.css("[data-rsvp-jobs]").to_a

      expect(dana_jobs.css("[data-rsvp-jobs-shift]").map { |row| [row.at_css("p").text, row["hidden"]] }).to eq([["Whole event", nil], ["Morning", nil], ["Afternoon", nil]])
      expect(sam_jobs.css("[data-rsvp-jobs-shift]").map { |row| row["hidden"].nil? }).to eq([true, false, true])
      expect(html.css("[data-rsvp-leaving-shift]").map { |note| [note.text.squish, note["hidden"].nil?] })
        .to eq([["Dana is confirmed as Cashier for Morning. Leaving Morning gives up that job.", false]])
    end

    it "gives up the job with the time slot, without an email to whoever did it" do
      expect { answer(dana, afternoon, by: dana, jobs: event.event_jobs.where(name: %w[Cashier Greeter])) }.not_to change(EventJobReleaseNotifier, :count)
      expect(plan(dana)).to eq("Afternoon (Greeter, volunteered)")
    end

    it "tells someone when an organizer in another family takes them out of a time slot" do
      told = emails do
        as(jo)
        post unit_event_family_rsvps_path(unit, event, format: :turbo_stream),
          params: {unit_membership_id: dana.id, unit_memberships: {dana.id.to_s => {response: "accepted", event_shift_ids: [afternoon.id.to_s]}}}
      end

      expect(told.map(&:first)).to eq(["Dana"])
      expect(told.first.last).to include("an organizer has taken you off Morning, so you're no longer on as Cashier (Morning). You're still going to Afternoon.")
    end

    it "signs a youth up only for jobs in their time slots" do
      answer(sam, afternoon, by: sam, jobs: event.event_jobs)
      expect(plan(sam)).to eq("Afternoon (Greeter, volunteered) · Driver, volunteered")
    end

    it "names the time slots on the event page, also after one is gone" do
      as(dana)
      get unit_event_path(unit, event)
      expect(html.text.squish).to include("1 cashier (Morning)").or include("Cashier (Morning)")

      # as events edited before #101 have it, or with nothing saved at all
      [[0, afternoon.id], [0], nil].each do |picks|
        event.rsvps.find_by(unit_membership: dana).update_columns(event_shift_ids: picks)
        {dana => [unit_event_path(unit, event), new_unit_event_family_rsvp_path(unit, event)],
         jo => [dashboard_unit_event_path(unit, event), edit_unit_event_path(unit, event)]}.each do |member, paths|
          paths.each do |path|
            as(member)
            get path
            expect(response).to have_http_status(:ok)
          end
        end
      end
    end
  end
end
