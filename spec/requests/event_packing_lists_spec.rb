# frozen_string_literal: true

require "rails_helper"

# Choosing, making and editing packing lists on the event form, and what the event page shows (#32)
describe "packing lists on events", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:organizer) { FactoryBot.create(:member, unit: unit, role: "event_organizer") }
  let(:member) { FactoryBot.create(:member, unit: unit) }
  let(:event) { FactoryBot.create(:event, :published, unit: unit) }
  let!(:basics) { unit.packing_lists.create!(name: "Overnight basics", items_text: "Sleeping bag - Rated to 30\nHeadlamp") }

  def page
    Nokogiri::HTML(response.body)
  end

  def save_list(method, path, **attributes)
    public_send(method, path, params: {packing_list: attributes, event_id: event.id}, as: :json)
  end

  describe "the event form" do
    it "lets an organizer choose, make and edit lists" do
      login_as(organizer.user, scope: :user)
      event.update!(packing_list_ids: [basics.id])
      get edit_unit_event_path(unit, event)

      expect(page.at_css(".rail-chip[data-packing-list-id='#{basics.id}']")["data-items"]).to eq("Sleeping bag - Rated to 30\nHeadlamp")
      expect(page.at_css("[name='event[packing_list_ids][]'][checked]")["value"]).to eq(basics.id.to_s)
      expect(response.body).to include("New packing list", "packing_list_dialog_title")
    end

    it "lets the organizer of a single event choose lists but not change them" do
      event.event_organizers.create!(unit_membership: member)
      login_as(member.user, scope: :user)
      get edit_unit_event_path(unit, event)

      expect(page.css("[name='event[packing_list_ids][]'][type=checkbox]").size).to eq(1)
      expect(page.at_css("#packing_list_dialog_title")).to be_nil
      expect(response.body).not_to match(/packing-lists#(edit|add)/)

      save_list(:patch, unit_packing_list_path(unit, basics), name: "Changed")
      expect(basics.reload.name).to eq("Overnight basics")
    end

    it "saves the choice, including choosing none" do
      login_as(admin.user, scope: :user)
      patch unit_event_path(unit, event), params: {event: {packing_list_ids: ["", basics.id]}}
      expect(event.reload.packing_lists).to eq([basics])

      patch unit_event_path(unit, event), params: {event: {packing_list_ids: [""]}}
      expect(event.reload.packing_lists).to be_empty
    end
  end

  describe "the dialog" do
    before { login_as(organizer.user, scope: :user) }

    it "makes a list and answers with its rows, chosen" do
      save_list(:post, unit_packing_lists_path(unit), name: "Winter", items_text: "Hat\nGloves - Waterproof")

      list = unit.packing_lists.find_by!(name: "Winter")
      expect(list.packing_list_items.map { |item| [item.name, item.description] }).to eq([["Hat", nil], ["Gloves", "Waterproof"]])
      expect(response.parsed_body["chip"]).to include("Winter", "2 items")
      expect(response.parsed_body["option"]).to include("checked", %(value="#{list.id}"))
    end

    it "says why a list can't be saved" do
      save_list(:post, unit_packing_lists_path(unit), name: "overnight BASICS")
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body["error"]).to eq("Name has already been taken")

      save_list(:patch, unit_packing_list_path(unit, basics), name: " ")
      expect(response.parsed_body["error"]).to eq("Name can't be blank")
    end

    it "tells how many other events share the list" do
      FactoryBot.create_list(:event, 2, unit: unit, packing_list_ids: [basics.id])
      event.update!(packing_list_ids: [basics.id])
      save_list(:patch, unit_packing_list_path(unit, basics), name: "Basics")

      expect(basics.reload.packing_list_items.size).to eq(2)
      expect(response.parsed_body["chip"]).to include("2 other events use this list")
    end

    it "doesn't reach another unit's lists" do
      other = FactoryBot.create(:packing_list, name: "Theirs")
      save_list(:patch, unit_packing_list_path(unit, other), name: "Mine")
      expect(other.reload.name).to eq("Theirs")
    end
  end

  describe "the event page" do
    before { login_as(member.user, scope: :user) }

    it "shows members the event's lists with items and notes" do
      event.update!(packing_list_ids: [basics.id])
      get unit_event_path(unit, event)

      expect(page.at_css("#packing_lists").text).to include("Overnight basics", "2 items", "Sleeping bag", "Rated to 30", "Headlamp")
    end

    it "shows what is in a list that is an item of another" do
      unit.packing_lists.create!(name: "Cook kit", items_text: "Stove\nPots")
      basics.update!(items_text: "Cook kit")
      event.update!(packing_list_ids: [basics.id])
      get unit_event_path(unit, event)

      expect(page.at_css("#packing_lists").text).to include("Stove, Pots")
    end

    it "leaves the section out without any, or with only empty ones" do
      event.update!(packing_list_ids: [FactoryBot.create(:packing_list, unit: unit).id])
      get unit_event_path(unit, event)
      expect(page.at_css("#packing_lists")).to be_nil
    end
  end
end
