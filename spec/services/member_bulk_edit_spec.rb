# frozen_string_literal: true

require "rails_helper"

RSpec.describe MemberBulkEdit do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:grace) { FactoryBot.create(:member, unit: unit, tag_list: ["Committee"]) }
  let(:tobi) { FactoryBot.create(:member, :youth, unit: unit, tag_list: ["Hawk Patrol", "Committee"]) }

  def edit(ids, actor: admin)
    described_class.new(unit, actor, ids)
  end

  describe "#update" do
    it "changes only what was chosen, for members of the unit" do
      outsider = FactoryBot.create(:member)

      result = edit([grace.id, tobi.id, outsider.id]).update(
        attributes: {"status" => "registered", "member_type" => "", "role" => "event_organizer"},
        add_tags: ["", "Eagle Patrol", "Den Chief"], remove_tags: ["Committee"],
        communication: {"via_email" => "false", "via_sms" => ""}
      )

      expect(result.count).to eq 2
      [grace, tobi].each(&:reload)
      expect([grace.status, grace.role, grace.member_type]).to eq %w[registered event_organizer adult]
      expect(tobi.member_type).to eq "youth"
      expect(grace.tag_list).to contain_exactly("Eagle Patrol", "Den Chief")
      expect(tobi.tag_list).to contain_exactly("Hawk Patrol", "Eagle Patrol", "Den Chief")
      expect(grace.prefers_contact?(via: :email)).to be(false)
      expect(grace.prefers_contact?(via: :sms)).to be(true)
      expect(outsider.reload.status).to eq "active"
    end

    it "won't change the admin's own role or status" do
      result = edit([admin.id, grace.id]).update(attributes: {"role" => "member", "status" => "inactive"})

      expect(admin.reload).to have_attributes(role: "admin", status: "active")
      expect(grace.reload.status).to eq "inactive"
      expect(result.notes).to eq ["Your own role and status weren't changed."]
    end

    it "ignores values that aren't allowed and counts only members that changed" do
      result = edit([grace.id]).update(attributes: {"role" => "owner", "status" => "active"})

      expect(result.count).to eq 0
      expect(grace.reload.role).to eq "member"
    end
  end

  describe "#destroy" do
    it "deletes members and what only belongs to them, and their account when it has no other unit" do
      event = FactoryBot.create(:event, unit: unit)
      MemberRelationship.create!(parent_unit_membership: grace, child_unit_membership: tobi)
      rsvp = event.rsvps.create!(unit_membership: tobi, respondent: grace, response: "accepted")
      own_rsvp = event.rsvps.create!(unit_membership: grace, respondent: grace, response: "accepted")
      user = grace.user

      result = edit([grace.id]).destroy

      expect(result.count).to eq 1
      expect(UnitMembership.exists?(grace.id)).to be(false)
      expect(User.exists?(user.id)).to be(false)
      expect(MemberRelationship.where(child_unit_membership: tobi)).to be_empty
      expect(EventRsvp.exists?(own_rsvp.id)).to be(false)
      expect(rsvp.reload.respondent).to eq tobi
    end

    it "keeps the account of someone who is in another unit" do
      FactoryBot.create(:member, user: grace.user, email: grace.email)

      edit([grace.id]).destroy

      expect(User.exists?(grace.user_id)).to be(true)
    end

    it "keeps the admin themselves, and members with payments or messages" do
      FactoryBot.create(:message, unit: unit, author: grace, sender: grace)

      result = edit([admin.id, grace.id, tobi.id]).destroy

      expect(result.count).to eq 1
      expect(UnitMembership.exists?(admin.id)).to be(true)
      expect(UnitMembership.exists?(grace.id)).to be(true)
      expect(result.notes.first).to include("#{admin.full_display_name} (that's you)", "(wrote messages)")
    end
  end
end
