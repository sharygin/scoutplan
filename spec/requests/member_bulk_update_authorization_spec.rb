# frozen_string_literal: true

require "rails_helper"

describe "bulk updating members", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:plain_member) { FactoryBot.create(:member, unit: unit) }
  let(:target) { FactoryBot.create(:member, unit: unit) }

  def bulk_update(unit, ids)
    post "/u/#{unit.to_param}/members/bulk_update", params: { members: ids, member: { status: "inactive" } }
  end

  it "lets an admin update members of their unit" do
    login_as(admin.user, scope: :user)

    bulk_update(unit, [target.id])

    expect(target.reload).to be_status_inactive
  end

  it "refuses a plain member" do
    login_as(plain_member.user, scope: :user)

    bulk_update(unit, [target.id])

    expect(target.reload).to be_status_active
  end

  it "ignores members of another unit" do
    other_admin = FactoryBot.create(:member, :admin)
    login_as(other_admin.user, scope: :user)

    bulk_update(other_admin.unit, [target.id])

    expect(target.reload).to be_status_active
  end
end
