# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Adding and removing family links", type: :request do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  let(:unit) { create(:unit) }
  let(:parent) { create(:unit_membership, unit: unit, member_type: "adult") }
  let(:youth) { create(:unit_membership, unit: unit, member_type: "youth") }
  let(:link) { parent.child_relationships.create!(child_unit_membership: youth) }

  def add_link(from: parent)
    post "/members/#{from.id}/relationships", params: {child_id: youth.id}
  end

  it "lets the unit's admins do both" do
    login_as(create(:unit_membership, :admin, unit: unit).user, scope: :user)
    expect { add_link }.to change { youth.reload.parents.to_a }.from([]).to([parent])
    delete "/relationships/#{MemberRelationship.last.id}"
    expect(youth.reload.parents).to be_empty
  end

  it "refuses a member linking themselves to someone's child" do
    login_as(parent.user, scope: :user)
    expect { add_link }.not_to change(MemberRelationship, :count)
  end

  it "refuses parents, youth, and admins of other units removing a link" do
    link
    [parent, youth, create(:unit_membership, :admin)].each do |member|
      login_as(member.user, scope: :user)
      delete "/relationships/#{link.id}"
      delete "/members/#{parent.id}/relationships/#{link.id}"
      expect(MemberRelationship.exists?(link.id)).to be(true)
    end
  end
end
