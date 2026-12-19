# frozen_string_literal: true

require "rails_helper"

# The member sheet's "RSVPs for all events" switch adds to the weekly digest, so it only shows
# while the unit sends one (#66)
describe "the RSVPs-for-all-events switch", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:member) { FactoryBot.create(:member, unit: unit) }

  before { login_as(admin.user, scope: :user) }

  def switch_shown?
    get "/u/#{unit.to_param}/members/#{member.id}/edit"
    response.body.include?("receives_all_rsvps")
  end

  it "shows while the unit sends a weekly digest" do
    unit.settings(:communication).update!(digest: "true")

    expect(switch_shown?).to be(true)
  end

  it "hides while the weekly digest is off" do
    unit.settings(:communication).update!(digest: "false")

    expect(switch_shown?).to be(false)
  end
end
