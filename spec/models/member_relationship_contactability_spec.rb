require "rails_helper"

RSpec.describe MemberRelationship, "and whether the child can be contacted", type: :model do
  let(:parent) { FactoryBot.create(:member) }
  let(:scout) { FactoryBot.create(:member, :youth, unit: parent.unit) }

  def contactable?
    UnitMembership.find(scout.id).contactable
  end

  def link
    described_class.create!(parent_unit_membership: parent, child_unit_membership: scout)
  end

  it "follows a parent being linked and unlinked" do
    expect(contactable?).to be(false)
    relationship = link
    expect(contactable?).to be(true)
    relationship.destroy!
    expect(contactable?).to be(false)
  end

  it "follows a link saved from either person's page" do
    UnitMembership.find(scout.id).update!(parent_relationships_attributes: [{parent_unit_membership_id: parent.id}])
    expect(contactable?).to be(true)
    described_class.last.destroy!
    UnitMembership.find(parent.id).update!(child_relationships_attributes: [{child_unit_membership_id: scout.id}])
    expect(contactable?).to be(true)
  end

  it "stays false when the parent can't be contacted" do
    parent.settings(:communication).update!(via_email: false, via_sms: false)
    parent.compute_contactability!
    link
    expect(contactable?).to be(false)
  end

  it "sends an event's messages to a youth with their own email, as well as the parent" do
    event = FactoryBot.create(:event, unit: parent.unit)
    link
    event.event_rsvps.create!(unit_membership: scout, respondent: parent, response: "accepted")
    expect(event.recipients).to contain_exactly(scout, parent)
  end

  it "follows the parent being deleted" do
    link
    UnitMembership.find(parent.id).destroy!
    expect(contactable?).to be(false)
  end
end
