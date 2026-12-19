# frozen_string_literal: true

require "rails_helper"

describe "a member's BSA member ID", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:member) { FactoryBot.create(:member, unit: unit) }

  def user_attributes(bsa_member_id)
    { id: member.user.id, first_name: member.user.first_name, last_name: member.user.last_name,
      bsa_member_id: bsa_member_id }
  end

  def update_as_admin(bsa_member_id)
    patch "/u/#{unit.to_param}/members/#{member.id}",
          params: { unit_membership: { user_attributes: user_attributes(bsa_member_id) } }
  end

  describe "in the member form" do
    before { login_as(admin.user, scope: :user) }

    it "offers the field" do
      get "/u/#{unit.to_param}/members/#{member.id}/edit"

      expect(response.body).to include('name="unit_membership[user_attributes][bsa_member_id]"')
    end

    it "saves the ID, without stray spaces pasted in with it" do
      update_as_admin(" 123456789 ")

      expect(member.user.reload.bsa_member_id).to eq("123456789")
    end

    it "clears the ID" do
      member.user.update!(bsa_member_id: "123456789")

      update_as_admin("")

      expect(member.user.reload.bsa_member_id).to be_nil
    end

    it "shows the ID on the member's page, ready to copy" do
      member.user.update!(bsa_member_id: "123456789")

      get "/u/#{unit.to_param}/members/#{member.id}"

      copy = Nokogiri::HTML(response.body).at_css("[data-controller='clipboard'][data-clipboard-text-value='123456789']")
      expect(copy.text).to include("BSA ID# 123456789")
    end
  end

  describe "in the member's own profile" do
    before { login_as(member.user, scope: :user) }

    it "offers the field" do
      get "/u/#{unit.to_param}/members/#{member.id}/profile/info"

      expect(response.body).to include('name="unit_membership[user_attributes][bsa_member_id]"')
    end

    it "saves the ID the member enters" do
      patch "/profiles/#{member.id}", params: { unit_membership: { user_attributes: user_attributes("123456789") } }

      expect(member.user.reload.bsa_member_id).to eq("123456789")
    end

    # the profile saved with update!, so a value the model refuses was a server error
    it "shows the form again with the problem, rather than failing, when the save is refused" do
      patch "/profiles/#{member.id}",
            params: { unit_membership: { user_attributes: user_attributes("123456789").merge(first_name: "") } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("first name can&#39;t be blank")
    end
  end
end
