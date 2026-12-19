# frozen_string_literal: true

require "rails_helper"

describe "editing a member's nickname", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:member) { FactoryBot.create(:member, unit: unit) }

  def user_attributes(nickname)
    { id: member.user.id, first_name: member.user.first_name, last_name: member.user.last_name, nickname: nickname }
  end

  describe "in the member form" do
    before { login_as(admin.user, scope: :user) }

    it "offers a nickname field" do
      get "/u/#{unit.to_param}/members/#{member.id}/edit"

      expect(response.body).to include('name="unit_membership[user_attributes][nickname]"')
    end

    it "saves the nickname an admin enters" do
      patch "/u/#{unit.to_param}/members/#{member.id}",
            params: { unit_membership: { user_attributes: user_attributes("Ave") } }

      expect(member.user.reload.nickname).to eq("Ave")
      expect(member.reload.display_first_name).to eq("Ave")
    end

    it "goes back to the first name when the nickname is cleared" do
      member.user.update!(nickname: "Ave")

      patch "/u/#{unit.to_param}/members/#{member.id}",
            params: { unit_membership: { user_attributes: user_attributes("  ") } }

      expect(member.user.reload.nickname).to be_nil
      expect(member.reload.display_first_name).to eq(member.user.first_name)
    end
  end

  describe "in the member's own profile" do
    before { login_as(member.user, scope: :user) }

    it "offers a nickname field" do
      get "/u/#{unit.to_param}/members/#{member.id}/profile/info"

      expect(response.body).to include('name="unit_membership[user_attributes][nickname]"')
    end

    it "saves the nickname the member enters" do
      patch "/profiles/#{member.id}", params: { unit_membership: { user_attributes: user_attributes("Ave") } }

      expect(member.user.reload.nickname).to eq("Ave")
    end
  end
end
