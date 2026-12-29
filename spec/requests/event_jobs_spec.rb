# frozen_string_literal: true

require "rails_helper"

# Jobs an event needs filled (#4): set on the event form, volunteered for on the RSVP sheet,
# confirmed or assigned on the dashboard, and shown on the event page.
describe "event jobs", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:parent) { FactoryBot.create(:member, unit: unit) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit,
      starts_at: 5.days.from_now, ends_at: 5.days.from_now + 8.hours, rsvp_closes_at: 3.days.from_now)
  end
  let!(:driver) { event.event_jobs.create!(name: "Driver", needed: 2, position: 0) }
  let!(:cashier) { event.event_jobs.create!(name: "Cashier", needed: 1, position: 1) }

  def as(member)
    login_as(member.user, scope: :user) # Warden's login_as lasts one request
  end

  def rsvp(response, job_ids = [], member: parent)
    as(member)
    post unit_event_family_rsvps_path(unit, event, format: :turbo_stream),
      params: {unit_memberships: {member.id.to_s => {response: response}},
               event_jobs: {member.id.to_s => [""] + job_ids.map(&:to_s)}}
  end

  def signup(job, member = parent)
    job.reload.signups.find_by(unit_membership: member)
  end

  def going(member)
    event.rsvps.create!(unit_membership: member, respondent: member, response: "accepted")
  end

  describe "the event form" do
    it "saves jobs added, changed and removed" do
      as(admin)
      patch unit_event_path(unit, event), params: {event: {event_jobs_attributes: {
        "0" => {id: driver.id, name: "Driver", needed: "3", audience: "adults", _destroy: "false"},
        "1" => {id: cashier.id, _destroy: "true"},
        "17" => {name: "Setup", needed: "2", audience: "anyone", position: "2", _destroy: "false"}
      }}}

      expect(event.reload.event_jobs.map { |job| [job.name, job.needed, job.audience] })
        .to eq([["Driver", 3, "adults"], ["Setup", 2, "anyone"]])
    end

    it "shows the jobs and the dialog to add one" do
      as(admin)
      get edit_unit_event_path(unit, event)
      html = Nokogiri::HTML(response.body)

      expect(html.css("[data-event-jobs-target=list] .event-job-text").map(&:text)).to eq(["Driver · 2", "Cashier · 1"])
      expect(html.at_css("dialog[data-event-jobs-target=dialog][hidden]")["class"]).to include("m-auto")
      hint = html.at_css("[data-controller=event-jobs] > p")
      expect(hint.text.squish).to eq("People going can volunteer when they RSVP. Organizer must approve volunteers in Event Dashboard.")
      expect(hint.at_css("span.text-red-600").text).to eq("Organizer must approve volunteers in Event Dashboard.")
    end
  end

  describe "the RSVP sheet" do
    it "offers each open job with how many are still needed" do
      as(parent)
      get "/u/#{unit.to_param}/schedule/#{event.id}/rsvps/popup"
      html = Nokogiri::HTML(response.body)

      expect(html.at_css(".rsvp-job-chips p").text).to eq("Willing to help")
      expect(html.css(".rsvp-job-chip").map { |chip| chip.text.squish }).to eq(["Driver · 2 needed", "Cashier · 1 needed"])
    end

    it "shows a filled job as filled, and leaves out a job for someone else" do
      other = FactoryBot.create(:member, unit: unit)
      going(other)
      cashier.signups.create!(unit_membership: other, confirmed_at: Time.current, confirmed_by: admin)
      event.event_jobs.create!(name: "Patrol leader", audience: "youth")

      as(parent)
      get "/u/#{unit.to_param}/schedule/#{event.id}/rsvps/popup"
      html = Nokogiri::HTML(response.body)

      expect(html.css(".rsvp-job-chips").text.squish).to include("Cashier · filled")
      expect(html.css(".rsvp-job-chips").text).not_to include("Patrol leader")
    end

    it "signs up someone going for the jobs they pick" do
      rsvp("accepted", [driver.id])

      expect(response).to have_http_status(:ok)
      expect(signup(driver)).to be_present
      expect(signup(driver)).not_to be_confirmed
      expect(signup(cashier)).to be_nil
    end

    it "takes them off a job they untick" do
      rsvp("accepted", [driver.id, cashier.id])
      rsvp("accepted", [cashier.id])

      expect(signup(driver)).to be_nil
      expect(signup(cashier)).to be_present
    end

    it "keeps a confirmed job when it is not sent back" do
      rsvp("accepted", [driver.id])
      signup(driver).confirm!(admin)
      rsvp("accepted", [])

      expect(signup(driver)).to be_confirmed
    end

    it "takes no new volunteers once a job is filled" do
      other = FactoryBot.create(:member, unit: unit)
      going(other)
      cashier.signups.create!(unit_membership: other, confirmed_at: Time.current, confirmed_by: admin)

      rsvp("accepted", [cashier.id])

      expect(signup(cashier)).to be_nil
    end

    it "signs up nobody who says Regrets, and Regrets takes them off" do
      rsvp("declined", [driver.id])
      expect(signup(driver)).to be_nil

      rsvp("accepted", [driver.id])
      signup(driver).confirm!(admin)
      rsvp("declined", [driver.id])

      expect(signup(driver)).to be_nil
    end

    it "ignores someone outside the family" do
      stranger = FactoryBot.create(:member, unit: unit)
      going(stranger)

      as(parent)
      post unit_event_family_rsvps_path(unit, event, format: :turbo_stream),
        params: {unit_memberships: {parent.id.to_s => {response: "accepted"}},
                 event_jobs: {stranger.id.to_s => [driver.id.to_s]}}

      expect(signup(driver, stranger)).to be_nil
    end
  end

  describe "the dashboard" do
    let(:volunteer) { FactoryBot.create(:member, unit: unit) }
    let!(:offer) do
      going(volunteer)
      driver.signups.create!(unit_membership: volunteer)
    end

    it "lists volunteers with Confirm, and those going to assign" do
      going(parent)
      as(admin)
      get dashboard_unit_event_path(unit, event)
      section = Nokogiri::HTML(response.body).at_css("#event_jobs_dashboard")

      driver_row = section.at_css("##{ActionView::RecordIdentifier.dom_id(driver)}")
      expect(driver_row.text.squish).to include("0 of 2 confirmed · 1 volunteered", volunteer.display_name, "Confirm")
      expect(driver_row.css("select option").map(&:text)).to include(parent.display_name)
      expect(driver_row.css("select option").map(&:text)).not_to include(volunteer.display_name)
    end

    it "confirms a volunteer and tells them" do
      as(admin)
      expect {
        patch unit_event_job_signup_path(unit, event, offer, format: :turbo_stream), params: {confirmed: true}
      }.to change(Noticed::Event, :count).by(1)

      expect(response.body).to include("event_jobs_dashboard")
      expect(offer.reload).to be_confirmed
      expect(offer.confirmed_by).to eq(admin)
    end

    it "un-confirms" do
      offer.confirm!(admin)
      as(admin)
      patch unit_event_job_signup_path(unit, event, offer, format: :turbo_stream), params: {confirmed: false}

      expect(offer.reload).not_to be_confirmed
    end

    it "assigns someone going, confirmed at once" do
      going(parent)
      as(admin)
      post unit_event_job_signups_path(unit, event, format: :turbo_stream),
        params: {event_job_id: cashier.id, unit_membership_id: parent.id}

      expect(signup(cashier)).to be_confirmed
    end

    it "offers those who haven't answered under their own heading, by who the job is for" do
      youth = FactoryBot.create(:member, :youth, unit: unit)
      parent
      cashier.update!(audience: "adults")
      as(admin)
      get dashboard_unit_event_path(unit, event)
      html = Nokogiri::HTML(response.body)
      names = ->(job) { html.css("##{ActionView::RecordIdentifier.dom_id(job)} optgroup[label^='No answer yet'] option").map(&:text) }

      expect(names.call(driver)).to include(parent.display_name, youth.display_name)
      expect(names.call(cashier)).to include(parent.display_name)
      expect(names.call(cashier)).not_to include(youth.display_name)
    end

    def assign(member, job = cashier)
      as(admin)
      post unit_event_job_signups_path(unit, event, format: :turbo_stream),
        params: {event_job_id: job.id, unit_membership_id: member.id}
    end

    it "marks someone who hasn't answered as going when assigning them" do
      assign(parent)

      expect(signup(cashier)).to be_confirmed
      expect(event.rsvps.find_by(unit_membership: parent)).to have_attributes(response: "accepted", respondent: admin)
    end

    it "won't assign someone who said Regrets, or who isn't who the job is for" do
      event.rsvps.create!(unit_membership: parent, respondent: parent, response: "declined")
      assign(parent)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(signup(cashier)).to be_nil

      other = FactoryBot.create(:member, unit: unit)
      cashier.update!(audience: "youth")
      assign(other)
      expect(event.rsvps.find_by(unit_membership: other)).to be_nil
    end

    it "won't pick time slots for someone who hasn't answered" do
      event.event_shifts.create!(name: "Morning")
      assign(parent)

      expect(event.rsvps.find_by(unit_membership: parent)).to be_nil
    end

    it "won't assign someone from another unit" do
      assign(FactoryBot.create(:member))

      expect(response).to have_http_status(:not_found)
    end

    it "is for organizers only" do
      as(parent)
      patch unit_event_job_signup_path(unit, event, offer, format: :turbo_stream), params: {confirmed: true}

      expect(offer.reload).not_to be_confirmed
    end
  end

  describe "the event page" do
    before do
      # upstream's weather panel needs an OpenWeather key; it has nothing to do with jobs
      allow_any_instance_of(EventCategory).to receive(:show_weather?).and_return(false)
      going(parent)
      driver.signups.create!(unit_membership: parent, confirmed_at: Time.current, confirmed_by: admin)
      cashier.signups.create!(unit_membership: parent)
    end

    it "tells everyone what's still needed and shows their jobs" do
      as(parent)
      get unit_event_path(unit, event)
      section = Nokogiri::HTML(response.body).at_css("#rsvp_section")

      expect(section.text.squish).to include("Still needed: 1 driver and 1 cashier. Volunteer when you RSVP.")
      expect(section.text.squish).to include("Driver", "Cashier · volunteered")
    end

    it "leaves how many have volunteered to the dashboard, for organizers too" do
      as(admin)
      get unit_event_path(unit, event)

      expect(Nokogiri::HTML(response.body).at_css("#rsvp_section").text.squish)
        .to include("Still needed: 1 driver and 1 cashier.")
    end
  end
end
