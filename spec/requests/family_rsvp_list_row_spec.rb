# frozen_string_literal: true

require "rails_helper"

describe "RSVPing from the events list", type: :request do
  let(:member) { FactoryBot.create(:member) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: member.unit,
      starts_at: 10.days.from_now, ends_at: 11.days.from_now)
  end

  before { login_as(member.user, scope: :user) }

  def opening_tag
    response.body[/<li[^<]*id="event_#{event.id}"/]
  end

  it "closes the form and sends back the same row the list shows" do
    event
    get list_unit_events_path(member.unit)
    row = opening_tag

    post unit_event_family_rsvps_path(member.unit, event),
      params: {unit_memberships: {member.id => {response: "accepted"}}},
      headers: {"Accept" => "text/vnd.turbo-stream.html", "Turbo-Frame" => "modal"}

    expect(response).to have_http_status(:ok)
    expect(row).to be_present
    expect(opening_tag).to eq(row)
    expect(response.body).to include(%(<turbo-stream action="update" target="modal">))
    expect(event.rsvps.find_by(unit_membership: member)).to be_accepted
  end
end
