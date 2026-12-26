require "rails_helper"

RSpec.describe "Email and text switches on the profile page", type: :request do
  include ActiveJob::TestHelper

  let(:parent) { FactoryBot.create(:member) }
  let(:scout) { FactoryBot.create(:member, :youth, unit: parent.unit) }

  before do
    MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: scout)
    UnitMembership.find(scout.id).save!
  end

  def switch(value)
    login_as parent.user, scope: :user
    perform_enqueued_jobs(only: ComputeChildContactabilityJob) do
      patch profile_path(parent), params: {unit_membership: {role: parent.role},
                                           settings: {communication: {via_email: value, via_sms: value}}}
    end
    [parent, scout].map { |member| UnitMembership.find(member.id).contactable }
  end

  it "decide at once whether the member and their children can be contacted" do
    expect(switch("false")).to eq([false, false])
    expect(switch("true")).to eq([true, true])
  end

  it "is up to date after email is switched off for a dead address" do
    parent.settings(:communication).update!(via_sms: false)
    parent.disable_delivery!(method: :email)
    expect(UnitMembership.find(parent.id).contactable).to be(false)
  end
end
