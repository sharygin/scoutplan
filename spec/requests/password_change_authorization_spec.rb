# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Changing a member's password", type: :request do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  let(:member) { create(:unit_membership, member_type: "adult") }
  let(:user) { member.user }

  def change_password_as(signed_in_user, target: member, user_id: target.user.id)
    login_as(signed_in_user, scope: :user) if signed_in_user
    patch profile_change_password_path(target), params: {
      unit_membership: {user_attributes: {id: user_id, password: "new-password", password_confirmation: "new-password"}}
    }
  end

  it "lets members change their own" do
    change_password_as(user)
    expect(user.reload.valid_password?("new-password")).to be(true)
    expect(user.password_changed_at).to be_present
  end

  it "lets parents change their child's" do
    child = create(:unit_membership, unit: member.unit, member_type: "youth")
    child.parent_relationships.create!(parent_unit_membership: member)
    change_password_as(user, target: child)
    expect(child.user.reload.valid_password?("new-password")).to be(true)
  end

  it "refuses someone from another unit" do
    change_password_as(create(:unit_membership, member_type: "adult").user)
    expect(response).to redirect_to(root_path)
    expect(user.reload.valid_password?("new-password")).to be(false)
  end

  it "refuses another member of the same unit, admins included" do
    change_password_as(create(:unit_membership, unit: member.unit, member_type: "adult", role: "admin").user)
    expect(user.reload.valid_password?("new-password")).to be(false)
  end

  it "refuses someone else's user id sent with one's own membership" do
    own = create(:unit_membership, member_type: "adult")
    begin
      change_password_as(own.user, target: own, user_id: user.id)
    rescue ActiveRecord::RecordNotFound
      nil # what production turns into a 404
    end
    expect(user.reload.valid_password?("new-password")).to be(false)
  end

  it "refuses someone who isn't signed in" do
    change_password_as(nil)
    expect(user.reload.valid_password?("new-password")).to be(false)
  end
end
