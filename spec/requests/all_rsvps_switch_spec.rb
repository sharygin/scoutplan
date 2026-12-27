# frozen_string_literal: true

require "rails_helper"

# The member sheet's "Show RSVP counts for all events in messages" switch (#66, #75)
describe "the RSVP counts switch", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:member) { FactoryBot.create(:member, unit: unit) }

  it "shows whether or not the unit sends a weekly digest, as other messages use it too" do
    %w[true false].each do |digest|
      unit.settings(:communication).update!(digest: digest)
      login_as(admin.user, scope: :user)
      get "/u/#{unit.to_param}/members/#{member.id}/edit"

      expect(response.body).to include("receives_all_rsvps", "Show RSVP counts for all events in messages")
    end
  end

  it "can't be changed by members, even for themselves" do
    login_as(member.user, scope: :user)
    patch "/u/#{unit.to_param}/members/#{member.id}",
      params: {unit_membership: {ical_suppress_declined: "false"}, settings: {communication: {receives_all_rsvps: "true"}}}

    expect(UnitMembership.find(member.id).settings(:communication).receives_all_rsvps.to_s).to eq("false")
  end
end
