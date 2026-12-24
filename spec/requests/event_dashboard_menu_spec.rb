# frozen_string_literal: true

require "rails_helper"

describe "the event dashboard's menu and the pages under it", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:member) { FactoryBot.create(:member, unit: unit) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, starts_at: 10.days.from_now, ends_at: 11.days.from_now)
  end
  let(:turbo) { {"Accept" => "text/vnd.turbo-stream.html"} }

  def menu
    get dashboard_unit_event_path(unit, event)
    Nokogiri::HTML(response.body).at_css("[data-dropdown-target=menu]").text
  end

  it "always has the roster and the history" do
    login_as(admin.user, scope: :user)

    expect(menu).to include("Printable roster", "RSVP history")
  end

  it "has payments only where the unit takes them and the event charges" do
    login_as(admin.user, scope: :user)
    event.update!(cost_adult: 20)
    expect(menu).not_to include("Payment history")

    Flipper.enable(:payments, unit)
    expect(menu).to include("Payment history")

    event.update!(cost_adult: 0)
    expect(menu).not_to include("Payment history")
  end

  it "brings the page underneath up to date when a name is moved" do
    login_as(admin.user, scope: :user)
    post unit_event_event_rsvps_path(unit, event),
      params: {event_rsvp: {response: "accepted", unit_membership_id: member.id}}, headers: turbo

    expect(response.body).to include('target="event_dashboard_summary"', 'target="rsvp_section"', %(target="event_#{event.id}"))
  end

  it "sends members no summary when they answer" do
    login_as(member.user, scope: :user)
    post unit_event_family_rsvps_path(unit, event),
      params: {unit_memberships: {member.id => {response: "accepted"}}}, headers: turbo

    expect(response.body).to include('target="rsvp_section"')
    expect(response.body).not_to include("event_dashboard_summary")
    expect(response.body).not_to include("event_dashboard_body")
  end
end
