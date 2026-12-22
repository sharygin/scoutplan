# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Letting youth RSVP, from a parent's profile", type: :request do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  let(:unit) { create(:unit, allow_youth_rsvps: true) }
  let(:parent) { create(:unit_membership, unit: unit, member_type: "adult") }
  let(:youth) { create(:unit_membership, unit: unit, member_type: "youth", allow_youth_rsvps: false) }
  let(:field) { "youth_rsvps[#{youth.id}]" }

  before do
    parent.child_relationships.create!(child_unit_membership: youth)
    login_as(parent.user, scope: :user)
  end

  def save(member, permissions)
    patch profile_path(member), params: {
      unit_membership: {user_attributes: {id: member.user.id, first_name: member.first_name}}, youth_rsvps: permissions
    }
  end

  it "has a switch per child on the parent's page, and none on the child's" do
    get edit_profile_path(parent)
    expect(response.body).to include(field)
    get edit_profile_path(youth)
    expect(response.body).not_to include("youth_rsvps[")
  end

  it "has none when the unit doesn't let youth RSVP" do
    unit.update!(allow_youth_rsvps: false)
    get edit_profile_path(parent)
    expect(response.body).not_to include(field)
  end

  it "saves the choice for the parent's own children only" do
    stranger = create(:unit_membership, unit: unit, member_type: "youth", allow_youth_rsvps: false)
    save(parent, {youth.id => "true", stranger.id => "true"})
    expect(youth.reload.allow_youth_rsvps).to be(true)
    expect(stranger.reload.allow_youth_rsvps).to be(false)

    save(parent, {youth.id => "false"})
    expect(youth.reload.allow_youth_rsvps).to be(false)
  end

  it "stays off for a child who can't be emailed" do
    youth.user.update!(email: User.generate_anonymous_email)
    save(parent, {youth.id => "true"})
    expect(youth.reload.allow_youth_rsvps).to be(false)
  end

  it "ends when the child's last parent is unlinked" do
    other_parent = create(:unit_membership, unit: unit, member_type: "adult")
    other_parent.child_relationships.create!(child_unit_membership: youth)
    youth.update!(allow_youth_rsvps: true)

    parent.child_relationships.destroy_all
    expect(youth.reload.allow_youth_rsvps).to be(true)
    other_parent.child_relationships.destroy_all
    expect(youth.reload.allow_youth_rsvps).to be(false)
  end
end
