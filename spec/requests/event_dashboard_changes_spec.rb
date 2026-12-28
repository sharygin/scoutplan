# frozen_string_literal: true

require "rails_helper"

# Names moved on the event dashboard are kept until the organizer saves (#29), so that trying
# things out sends nobody anything.
describe "unsaved changes on the event dashboard", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:jo) { FactoryBot.create(:member, unit: unit) }
  let(:eli) { FactoryBot.create(:member, unit: unit) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit,
      starts_at: 5.days.from_now, ends_at: 5.days.from_now + 8.hours, rsvp_closes_at: 3.days.from_now)
  end
  let!(:driver) { event.event_jobs.create!(name: "Driver", needed: 2) }

  before { unit.settings(:communication).update!(rsvp_confirmation: "true") }

  before { [jo, eli].zip(%w[Jo Eli]).each { |member, name| member.user.update!(first_name: name, nickname: nil) } }

  def answer(member, response = "accepted", respondent: member)
    event.rsvps.create!(unit_membership: member, respondent: respondent, response: response)
  end

  def response_of(member)
    event.rsvps.find_by(unit_membership: member)&.response
  end

  # What the response puts in place of an element
  def redrawn(target)
    Nokogiri::HTML(response.body).at_css("turbo-stream[target=#{target}] template")
  end

  # Sends one more change with those the form holds, as the page does
  def preview(change = {}, form: {}, as: admin)
    login_as(as.user, scope: :user)
    post preview_dashboard_changes_unit_event_path(unit, event, format: :turbo_stream), params: form.merge(change)
    redrawn("dashboard_changes")
  end

  def save(form)
    login_as(admin.user, scope: :user)
    post dashboard_changes_unit_event_path(unit, event, format: :turbo_stream), params: form
  end

  def move(member, response)
    {change: "move", member: member.id, response: response}
  end

  def fields(form)
    form.css("input[type=hidden]").to_h { |input| [input["name"], input["value"]] }.slice(*form.css("input").pluck("name").grep(/\A(rsvps|jobs)/))
  end

  describe "a preview" do
    it "shows the move and who will hear of it, but saves and sends nothing" do
      answer(eli)
      saved = -> { [Noticed::Event.count, event.rsvps.pluck(:unit_membership_id, :response)] }
      bar = nil
      expect { bar = preview(move(jo, "accepted"), form: {rsvps: {eli.id => "declined"}}) }.not_to change(&saved)

      expect(bar.text.squish).to include("2 unsaved changes", "Send a confirmation to Eli and Jo")
      expect(fields(bar)).to eq("rsvps[#{eli.id}]" => "declined", "rsvps[#{jo.id}]" => "accepted")
      body = redrawn("event_dashboard_body")
      expect(body.at_css("#rsvps_accepted .unsaved").text).to include(jo.display_name)
      expect(body.at_css("#rsvps_declined .unsaved").text).to include(eli.display_name)
    end

    it "leaves no trace in the RSVP history" do
      answer(eli)
      expect { preview(move(eli, "declined")) }.not_to change(PaperTrail::Version, :count)
    end

    it "forgets a name that ends up where it started, and one put back" do
      answer(eli)
      expect(fields(preview(move(eli, "accepted"), form: {rsvps: {eli.id => "declined"}}))).to be_empty
      expect(fields(preview({change: "undo", member: eli.id}, form: {rsvps: {eli.id => "declined"}}))).to be_empty
      expect(fields(preview(move(jo, "none")))).to be_empty
    end

    # Nobody inactive is asked, so they're on the dashboard only while they have an RSVP
    it "keeps an inactive person whose RSVP is taken away in view until that's saved" do
      answer(eli)
      eli.update!(status: "inactive")
      form = fields(preview(move(eli, "none")))
      row = redrawn("event_dashboard_body").at_css("#members_registered .unsaved")
      expect(row&.text.to_s.squish).to include(eli.display_name, "Inactive")
      expect(row.at_css("button")["title"]).to eq("Put #{eli.display_name} back")

      preview({change: "undo", member: eli.id}, form: form)
      expect(redrawn("event_dashboard_body").at_css("#rsvps_accepted").text).to include(eli.display_name)

      save(form)
      expect(response_of(eli)).to be_nil
      expect(redrawn("event_dashboard_body").text).not_to include(eli.display_name)
    end

    it "says when nobody will hear" do
      answer(eli)
      expect(preview(move(eli, "none")).text).to include("Nobody will be notified")

      unit.settings(:communication).update!(rsvp_confirmation: "false")
      expect(preview(move(jo, "accepted")).text).to include("Nobody will be notified")
    end

    it "keeps the choice not to send" do
      expect(preview(move(jo, "accepted")).at_css("input[type=checkbox]")["checked"]).to be_present
      bar = preview(move(eli, "accepted"), form: {rsvps: {jo.id => "accepted"}, notify: "0"})
      expect(bar.at_css("input[type=checkbox]")["checked"]).to be_nil
    end

    it "marks someone assigned a job as going, until they are moved or put back" do
      unit.settings(:communication).update!(rsvp_confirmation: "false")
      bar = preview({change: "job", job: driver.id, member: jo.id, state: "confirmed"})
      expect(bar.text.squish).to include("1 unsaved change", "Send a confirmation to Jo")
      expect(redrawn("event_dashboard_body").at_css("#rsvps_accepted .unsaved").text).to include(jo.display_name)

      staged = {jobs: {driver.id => {jo.id => "confirmed"}}}
      expect(fields(preview(move(jo, "none"), form: staged))).to be_empty
      expect(fields(preview(move(jo, "declined"), form: staged))).to eq("rsvps[#{jo.id}]" => "declined")
      expect(fields(preview({change: "undo", member: jo.id}, form: staged))).to be_empty
      expect(fields(preview({change: "job", job: driver.id, member: jo.id, state: "volunteered"}, form: staged))).to be_empty
    end

    it "is for organizers only" do
      preview(move(jo, "accepted"), as: jo)
      expect(response.body).not_to include("event_dashboard_body")
    end
  end

  describe "saving" do
    it "saves everything and sends one confirmation each" do
      answer(eli)
      save_all = -> { save(rsvps: {jo.id => "accepted", eli.id => "declined"}, jobs: {driver.id => {jo.id => "confirmed"}}, notify: "1") }

      expect(&save_all).to change(EventRsvpConfirmation, :count).by(2).and change(EventJobConfirmationNotifier, :count).by(1)
      expect([response_of(jo), response_of(eli)]).to eq(%w[accepted declined])
      expect(driver.signups.confirmed.map(&:unit_membership)).to eq([jo])
      expect(fields(redrawn("dashboard_changes"))).to be_empty
    end

    it "sends nothing when unticked, for RSVPs or jobs" do
      expect { save(rsvps: {eli.id => "accepted"}, jobs: {driver.id => {jo.id => "confirmed"}}, notify: "0") }
        .not_to change(Noticed::Event, :count)
      expect([response_of(jo), response_of(eli)]).to eq(%w[accepted accepted])
    end

    it "tells those who were confirmed for a job and no longer are, once each, unless unticked" do
      [jo, eli].each do |member|
        answer(member)
        driver.signups.create!(unit_membership: member, confirmed_at: Time.current, confirmed_by: admin)
      end
      unit.settings(:communication).update!(rsvp_confirmation: "false")

      form = {rsvps: {eli.id => "declined"}, jobs: {driver.id => {jo.id => "volunteered"}}}

      expect { expect(preview(form: form).text).to include("Send a confirmation to").and include("Jo").and include("Eli") }
        .not_to change(Noticed::Event, :count)
      expect { save(form) }.to change(EventJobReleaseNotifier, :count).by(2)
      expect(EventJobReleaseNotifier.all.flat_map { |notice| notice.notifications.map(&:recipient) }).to match_array([jo, eli])
      expect(driver.reload.signups.map { |signup| [signup.unit_membership, signup.confirmed?] }).to eq([[jo, false]])
    end

    it "says nothing of a lost job when unticked, or once the event has started" do
      answer(jo)
      signup = driver.signups.create!(unit_membership: jo, confirmed_at: Time.current, confirmed_by: admin)
      expect { save(jobs: {driver.id => {jo.id => "volunteered"}}, notify: "0") }.not_to change(Noticed::Event, :count)

      signup.reload.update_columns(confirmed_at: Time.current)
      event.update_columns(starts_at: 1.hour.ago)
      expect { save(rsvps: {jo.id => "declined"}) }.not_to change(Noticed::Event, :count)
      expect(driver.reload.signups).to be_empty
    end

    it "asks parents to approve what a youth organizer answers, even when unticked" do
      youth = FactoryBot.create(:member, :youth, unit: unit)
      jo.child_relationships.create!(child_unit_membership: youth)
      event.event_organizers.create!(unit_membership: youth, assigned_by: admin)
      form = {rsvps: {youth.id => "accepted"}}
      expect(preview(form: form, as: youth).text).to include("Jo", "will be asked to approve")

      login_as(youth.user, scope: :user)
      expect { post dashboard_changes_unit_event_path(unit, event, format: :turbo_stream), params: form.merge(notify: "0") }
        .to change(EventRsvpConfirmation, :count).by(1)
    end

    it "won't take someone from another unit" do
      save(rsvps: {FactoryBot.create(:member).id => "accepted"})
      expect(response).to have_http_status(:not_found)
    end
  end

  it "lists the event's tags beside the jobs, and without any" do
    checks = -> {
      login_as(admin.user, scope: :user)
      get dashboard_unit_event_path(unit, event)
      Nokogiri::HTML(response.body).at_css("#event_dashboard_body > div").text.squish
    }
    Event.find(event.id).update!(tag_list: ["Hawk Patrol"])
    expect(checks.call).to match(/\AHawk Patrol ?0 of 2 jobs filled\z/)
    driver.destroy!
    expect(checks.call).to eq("Hawk Patrol")
    Event.find(event.id).update!(tag_list: [])
    expect(checks.call).not_to include("Hawk Patrol")
  end
end
