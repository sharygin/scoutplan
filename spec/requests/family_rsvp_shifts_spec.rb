# frozen_string_literal: true

require "rails_helper"

# RSVPs on a shift event: Going!/Regrets for each person, with the time slots they picked (#69)
describe "RSVPing to an event with time slots", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:parent) { FactoryBot.create(:member, unit: unit) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit,
      starts_at: 5.days.from_now, ends_at: 5.days.from_now + 8.hours, rsvp_closes_at: 3.days.from_now)
  end
  let!(:morning) { event.event_shifts.create!(name: "9–12") }
  let!(:afternoon) { event.event_shifts.create!(name: "12–3") }

  # Warden's login_as lasts one request
  before { login_as(parent.user, scope: :user) }

  def rsvp(response, shift_ids = nil)
    login_as(parent.user, scope: :user)
    attributes = {response: response}
    attributes[:event_shift_ids] = shift_ids.map(&:to_s) if shift_ids
    post unit_event_family_rsvps_path(unit, event, format: :turbo_stream),
      params: {unit_memberships: {parent.id.to_s => attributes}}
  end

  def saved_rsvp
    event.rsvps.find_by(unit_membership: parent)
  end

  it "saves Going! with the time slots picked" do
    rsvp("accepted", [morning.id, afternoon.id])

    expect(response).to have_http_status(:ok)
    expect(saved_rsvp).to be_accepted
    expect(saved_rsvp.event_shift_ids).to contain_exactly(morning.id, afternoon.id)
  end

  it "leaves Going! with no time slot unsaved" do
    rsvp("accepted", [])

    expect(saved_rsvp).to be_nil
  end

  it "keeps an earlier answer when Going! arrives with no time slot" do
    rsvp("accepted", [morning.id])
    rsvp("accepted", [])

    expect(saved_rsvp.event_shift_ids).to eq([morning.id])
  end

  it "clears the time slots on Regrets" do
    rsvp("accepted", [morning.id])
    rsvp("declined", [afternoon.id])

    expect(saved_rsvp).to be_declined
    expect(saved_rsvp.event_shift_ids).to be_empty
  end

  it "ignores time slots from another event" do
    other = FactoryBot.create(:event, :published, :requires_rsvp, unit: unit,
      starts_at: 6.days.from_now, ends_at: 6.days.from_now + 1.hour)
    stray = other.event_shifts.create!(name: "elsewhere")

    rsvp("accepted", [morning.id, stray.id])

    expect(saved_rsvp.event_shift_ids).to eq([morning.id])
  end

  it "shows Going!/Regrets and a chip for each time slot" do
    get "/u/#{unit.to_param}/schedule/#{event.id}/rsvps/popup"
    html = Nokogiri::HTML(response.body)

    expect(html.css("input[type=radio][name='unit_memberships[#{parent.id}][response]']").map { |r| r["value"] })
      .to contain_exactly("accepted", "declined")
    chips = html.css("[data-rsvp-shifts] label").map { |label| label.text.strip }
    expect(chips).to eq(["9–12", "12–3"])
    expect(html.at_css("[data-rsvp-shifts] p").text).to eq("Time slots")
  end

  it "saves a plain event's answer as before" do
    plain = FactoryBot.create(:event, :published, :requires_rsvp, unit: unit,
      starts_at: 6.days.from_now, ends_at: 6.days.from_now + 1.hour, rsvp_closes_at: 4.days.from_now)

    post unit_event_family_rsvps_path(unit, plain, format: :turbo_stream),
      params: {unit_memberships: {parent.id.to_s => {response: "accepted"}}}

    expect(plain.rsvps.find_by(unit_membership: parent)).to be_accepted
  end
end
