# frozen_string_literal: true

require "rails_helper"

# "Confirm each RSVP" on the event form (#75)
RSpec.describe "The event form's RSVP confirmation switch", type: :request do
  let(:event) { FactoryBot.create(:event, :published, :requires_rsvp) }

  before { login_as(FactoryBot.create(:member, :admin, unit: event.unit).user, scope: :user) }

  it "starts off, and saves" do
    get edit_unit_event_path(event.unit, event)
    switch = Nokogiri::HTML(response.body).at_css("input[type=checkbox][name='event[rsvp_confirmations]']")
    expect(switch["checked"]).to be_nil

    patch unit_event_path(event.unit, event), params: {event: {title: event.title, rsvp_confirmations: "true"}}
    expect(event.reload).to be_rsvp_confirmations
  end
end
