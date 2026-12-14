# frozen_string_literal: true

require "rails_helper"

describe "packing list authorization", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit, role: "event_organizer") }
  let(:plain_member) { FactoryBot.create(:member, unit: unit) }
  let(:packing_list) { FactoryBot.create(:packing_list, unit: unit, name: "Summer camp") }

  def lists_path
    "/u/#{unit.to_param}/packing_lists"
  end

  def items_path
    "#{lists_path}/#{packing_list.id}/packing_list_items"
  end

  describe "creating a packing list (the event form's \"Make one now\" link)" do
    it "lets an event organizer open the form and save a list" do
      login_as(organizer.user, scope: :user)

      get "#{lists_path}/new"
      expect(response).to have_http_status(:ok)

      expect { post lists_path, params: {packing_list: {name: "Winter camp"}} }
        .to change { unit.packing_lists.count }.by(1)
    end

    it "refuses a plain member" do
      login_as(plain_member.user, scope: :user)

      expect { post lists_path, params: {packing_list: {name: "Winter camp"}} }
        .not_to change(PackingList, :count)
    end
  end

  describe "viewing and renaming a packing list" do
    it "shows a list to an event organizer, without the delete button" do
      login_as(organizer.user, scope: :user)

      get "#{lists_path}/#{packing_list.id}"

      expect(response.body).to include("Summer camp")
      expect(response.body).not_to include("Delete this packing list")
    end

    it "renames rather than deletes the list" do
      login_as(organizer.user, scope: :user)

      get "#{lists_path}/#{packing_list.id}/edit"
      expect(response).to have_http_status(:ok)

      patch "#{lists_path}/#{packing_list.id}", params: {packing_list: {name: "Summer camp 2027"}}
      expect(packing_list.reload.name).to eq("Summer camp 2027")
    end

    it "refuses a plain member" do
      login_as(plain_member.user, scope: :user)

      patch "#{lists_path}/#{packing_list.id}", params: {packing_list: {name: "Renamed"}}

      expect(packing_list.reload.name).to eq("Summer camp")
    end
  end

  describe "deleting a packing list" do
    it "is left to admins" do
      login_as(organizer.user, scope: :user)

      delete "#{lists_path}/#{packing_list.id}"

      expect(PackingList.exists?(packing_list.id)).to be(true)
    end

    it "works for an admin" do
      login_as(admin.user, scope: :user)

      delete "#{lists_path}/#{packing_list.id}"

      expect(PackingList.exists?(packing_list.id)).to be(false)
    end
  end

  describe "packing list items" do
    let!(:item) { packing_list.packing_list_items.create!(name: "Tent") }

    it "lets an event organizer add, rename and remove items" do
      login_as(organizer.user, scope: :user)

      expect { post items_path, params: {packing_list_item: {name: "Stove"}} }
        .to change { packing_list.packing_list_items.count }.by(1)

      patch "#{items_path}/#{item.id}", params: {packing_list_item: {name: "Two-person tent"}}
      expect(item.reload.name).to eq("Two-person tent")

      expect { delete "#{items_path}/#{item.id}" }.to change { packing_list.packing_list_items.count }.by(-1)
    end

    it "refuses a plain member" do
      login_as(plain_member.user, scope: :user)

      post items_path, params: {packing_list_item: {name: "Stove"}}
      patch "#{items_path}/#{item.id}", params: {packing_list_item: {name: "Hammock"}}
      delete "#{items_path}/#{item.id}"

      expect(packing_list.packing_list_items.pluck(:name)).to eq(["Tent"])
    end
  end

  describe "adding a location while editing an event" do
    let(:event) { FactoryBot.create(:event, unit: unit) }

    it "works for an event organizer, who can edit every event" do
      event # the event factory creates a location of its own; build it up front
      login_as(organizer.user, scope: :user)

      expect do
        post "/u/#{unit.to_param}/locations.json", params: {location: {name: "Trailhead"}, event_id: event.id}
      end.to change { unit.locations.count }.by(1)
    end
  end
end
