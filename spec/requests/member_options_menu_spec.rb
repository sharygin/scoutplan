# frozen_string_literal: true

require "rails_helper"

describe "the Members page options", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:plain_member) { FactoryBot.create(:member, unit: unit) }
  let!(:inactive) { FactoryBot.create(:member, :inactive, unit: unit) }
  let(:base) { "/u/#{unit.to_param}/members" }

  it "gives admins the menu, bulk edit and every member" do
    login_as(admin.user, scope: :user)

    get base

    expect(response.body).to include('aria-label="Member options"', "Show inactive members", "Import / export",
      'id="bulk_edit_form"', "bulk_member_#{inactive.id}")
  end

  it "gives other members neither the menu nor inactive members" do
    login_as(plain_member.user, scope: :user)

    get base

    expect(response.body).not_to include("Member options", "bulk_edit_form")
    expect(response.body).not_to include(inactive.full_display_name)
  end

  it "saves a bulk edit and says how many changed" do
    login_as(admin.user, scope: :user)

    post "#{base}/bulk_update", params: {members: [plain_member.id], member: {status: "inactive"}}

    expect(response).to redirect_to(base)
    expect(flash[:notice]).to eq "1 member updated."
    expect(plain_member.reload).to be_status_inactive
  end

  it "deletes members for an admin only" do
    login_as(plain_member.user, scope: :user)
    post "#{base}/bulk_destroy", params: {members: [inactive.id]}
    expect(UnitMembership.exists?(inactive.id)).to be(true)

    login_as(admin.user, scope: :user)
    post "#{base}/bulk_destroy", params: {members: [inactive.id]}
    expect(UnitMembership.exists?(inactive.id)).to be(false)
    expect(flash[:notice]).to eq "1 member deleted."
  end
end
