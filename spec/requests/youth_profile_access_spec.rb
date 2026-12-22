# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Youth and their profiles", type: :request do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  let(:unit) { create(:unit) }
  let(:parent) { create(:unit_membership, unit: unit, member_type: "adult") }
  let(:youth) { create(:unit_membership, unit: unit, member_type: "youth", allow_youth_rsvps: false) }
  let(:sibling) { create(:unit_membership, unit: unit, member_type: "youth") }

  before do
    [youth, sibling].each { |child| parent.child_relationships.create!(child_unit_membership: child) }
  end

  def change_password(member)
    patch profile_change_password_path(member), params: {
      unit_membership: {user_attributes: {id: member.user.id, password: "new-password",
                                          password_confirmation: "new-password", first_name: "Changed"}}
    }
  end

  context "when signed in as the youth" do
    before { login_as(youth.user, scope: :user) }

    it "opens their profile, with only the display and password pages on it" do
      get profile_unit_member_path(unit, youth)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(display_unit_member_path(youth), security_unit_member_path(youth))
      expect(response.body).not_to include(info_unit_member_path(youth))
      expect(response.body).not_to include("Edit family member profiles")
    end

    it "opens the display and password pages, but not personal information" do
      get display_unit_member_path(unit, youth)
      expect(response).to have_http_status(:ok)
      get security_unit_member_path(unit, youth)
      expect(response).to have_http_status(:ok)
      [info_unit_member_path(unit, youth), edit_profile_path(youth)].each do |path|
        get path
        expect(response).to redirect_to(root_path)
      end
    end

    it "changes their password and nothing else with it" do
      first_name = youth.first_name
      change_password(youth)
      expect(youth.user.reload.valid_password?("new-password")).to be(true)
      expect(youth.user.first_name).to eq(first_name)
    end

    it "saves the display setting but ignores what belongs to parents" do
      email = youth.user.email
      patch profile_path(youth), params: {
        unit_membership: {allow_youth_rsvps: "true",
                          user_attributes: {id: youth.user.id, first_day_of_week: 1, email: "mine@example.com"}},
        settings: {communication: {via_email: "false"}}
      }
      youth.reload
      expect(youth.user.first_day_of_week).to eq(1)
      expect(youth.user.email).to eq(email)
      expect(youth.allow_youth_rsvps).to be(false)
      expect(youth.settings(:communication).via_email.to_s).to eq("true")
    end

    it "can't open or change a parent's or sibling's profile" do
      [parent, sibling].each do |relative|
        [profile_unit_member_path(unit, relative), info_unit_member_path(unit, relative),
          display_unit_member_path(unit, relative), security_unit_member_path(unit, relative)].each do |path|
          get path
          expect(response).to redirect_to(root_path)
        end
        change_password(relative)
        expect(relative.user.reload.valid_password?("new-password")).to be(false)
        patch profile_path(relative), params: {
          unit_membership: {user_attributes: {id: relative.user.id, first_day_of_week: 1}}
        }
        expect(relative.user.reload.first_day_of_week).to eq(0)
      end
    end
  end

  context "when signed in as the parent" do
    before { login_as(parent.user, scope: :user) }

    it "still lists the children and saves all of a child's settings" do
      get profile_unit_member_path(unit, parent)
      expect(response.body).to include(profile_unit_member_path(unit, youth), profile_unit_member_path(unit, sibling),
        info_unit_member_path(parent))

      patch profile_path(youth), params: {
        unit_membership: {allow_youth_rsvps: "true", user_attributes: {id: youth.user.id, email: "kid@example.com"}}
      }
      expect(youth.reload.allow_youth_rsvps).to be(true)
      expect(youth.user.reload.email).to eq("kid@example.com")
    end
  end
end
