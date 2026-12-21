# frozen_string_literal: true

require "rails_helper"

RSpec.describe User do
  describe "#destroy" do
    it "leaves alone the family links of a membership that shares its id" do
      unit = FactoryBot.create(:unit)
      parent = FactoryBot.create(:member, unit: unit)
      child = FactoryBot.create(:member, :youth, unit: unit)
      child.update_columns(id: 987_654)
      link = MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership_id: 987_654)
      bystander = FactoryBot.create(:user)
      bystander.update_columns(id: 987_654)

      User.find(987_654).destroy!

      expect(MemberRelationship.exists?(link.id)).to be(true)
    end
  end
end
