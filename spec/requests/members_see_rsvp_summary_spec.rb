# frozen_string_literal: true

require "rails_helper"

# Unit Settings → Policies: whether members who aren't organizers see the RSVP counts on the event page
describe "showing RSVP counts to all members", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:member) { FactoryBot.create(:member, unit: unit) }
  let(:other) { FactoryBot.create(:member, unit: unit) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, starts_at: 10.days.from_now, ends_at: 11.days.from_now)
  end
  let(:turbo) { {"Accept" => "text/vnd.turbo-stream.html"} }

  before { event.rsvps.create!(unit_membership: other, respondent: other, response: :accepted) }

  def show_to_members
    unit.settings(:permissions).update!(members_see_rsvp_summary: "true")
  end

  def summary_for(person)
    login_as(person.user, scope: :user)
    get unit_event_path(unit, event)
    Nokogiri::HTML(response.body).at_css("#event_dashboard_summary")
  end

  it "is off by default" do
    expect(summary_for(member)).to be_nil
  end

  it "is switched by an admin in the policy settings" do
    login_as(admin.user, scope: :user)
    get unit_setting_path(unit, "policies")
    expect(response.body).to include("Show RSVP counts to all members")

    patch unit_path(unit), params: {settings: {permissions: {members_see_rsvp_summary: "true"}}}
    expect(unit.reload.members_see_rsvp_summary?).to be(true)
  end

  it "shows members the counts, without names or a way into the dashboard" do
    show_to_members
    summary = summary_for(member)

    expect(summary.text.squish).to include("1Going", "0Declined")
    expect(summary.text).not_to include(other.display_name)
    expect(summary.at_css("a")).to be_nil

    begin
      get dashboard_unit_event_path(unit, event)
      expect(response).not_to be_successful
    rescue Pundit::NotAuthorizedError
      nil
    end
  end

  it "always links organizers to the dashboard" do
    expect(summary_for(admin).at_css("a")["href"]).to eq(dashboard_unit_event_path(unit, event))
  end

  it "updates a member's counts, but never sends them the lists" do
    show_to_members
    login_as(member.user, scope: :user)
    post unit_event_event_rsvps_path(unit, event),
      params: {event_rsvp: {response: "accepted", unit_membership_id: member.id}}, headers: turbo

    expect(response.body).to include('target="event_dashboard_summary"')
    expect(response.body).not_to include("event_dashboard_body")
  end
end
