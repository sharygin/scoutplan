# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Tag manager", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:organizer) { FactoryBot.create(:member, unit: unit, role: "event_organizer") }
  let(:event) { FactoryBot.create(:event, :published, unit: unit, tag_list: ["Hawk Patrol"]) }

  def as(member)
    login_as(member.user, scope: :user)
  end

  def names
    unit.unit_tags.reload.map(&:name)
  end

  before { event }

  it "lists the unit's tags with how much each is used" do
    unit.unit_tags.create!(name: "Fundraiser")
    as admin
    get unit_unit_tags_path(unit)
    # the error page quotes this file, so the text alone proves nothing
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Hawk Patrol", "1 event", "Fundraiser", "Not used")
  end

  it "keeps everyone else out" do
    as organizer
    get unit_unit_tags_path(unit)
    expect(response.body).not_to include("Hawk Patrol")
    as organizer
    post unit_unit_tags_path(unit), params: {unit_tag: {name: "Mine"}}
    expect(names).to eq(["Hawk Patrol"])
  end

  it "adds a tag, but not twice" do
    as admin
    post unit_unit_tags_path(unit), params: {unit_tag: {name: "Fundraiser", color: "teal"}}
    expect(unit.unit_tags.find_by(name: "Fundraiser").color).to eq("teal")
    as admin
    post unit_unit_tags_path(unit), params: {unit_tag: {name: "fundraiser"}}
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("is already a tag")
  end

  it "offers to merge when renaming to a tag there already is" do
    other = unit.unit_tags.create!(name: "Hawks", color: "red")
    old = unit.unit_tags.find_by(name: "Hawk Patrol")
    as admin
    patch unit_unit_tag_path(unit, old), params: {unit_tag: {name: "hawks"}}
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("already a tag called")
    as admin
    patch unit_unit_tag_path(unit, old), params: {unit_tag: {name: "hawks"}, merge: "1"}
    expect(names).to eq(["Hawks"])
    expect(other.reload.color).to eq("red")
    expect(Event.find(event.id).tag_list).to eq(["Hawks"])
  end

  it "merges and deletes the ticked tags" do
    unit.unit_tags.create!(name: "Fundraiser")
    as admin
    post bulk_unit_unit_tags_path(unit), params: {tag_ids: unit.unit_tags.ids, operation: "merge", name: "Everything"}
    expect(names).to eq(["Everything"])
    as admin
    post bulk_unit_unit_tags_path(unit), params: {tag_ids: unit.unit_tags.ids, operation: "delete"}
    expect(names).to be_empty
    expect(Event.find(event.id).tag_list).to be_empty
  end

  it "ignores another unit's tags" do
    theirs = FactoryBot.create(:unit).unit_tags.create!(name: "Theirs")
    as admin
    post bulk_unit_unit_tags_path(unit), params: {tag_ids: [theirs.id], operation: "delete"}
    expect(theirs.reload).to be_present
  end

  describe "who can create tags" do
    def tag_event(member, tags)
      as member
      patch unit_event_path(unit, event), params: {event: {title: event.title, tag_list: ["", *tags]}}
      Event.find(event.id).tag_list
    end

    it "lets organizers do so at first" do
      expect(tag_event(organizer, ["Hawk Patrol", "New"])).to contain_exactly("Hawk Patrol", "New")
      expect(names).to include("New")
    end

    it "can be left to admins" do
      as admin
      patch creation_unit_unit_tags_path(unit), params: {settings: {only_admins_create: "true"}}
      expect(tag_event(organizer, ["hawk patrol", "New"])).to eq(["Hawk Patrol"])
      as organizer
      get edit_unit_event_path(unit, event)
      expect(response).to have_http_status(:ok)
      picker = Nokogiri::HTML(response.body).at_css("#tags_popup")
      expect(picker.text).to include("Hawk Patrol")
      expect(picker.at_css("[data-searchable-list-target=newValuePrompt]")).to be_nil
      expect(tag_event(admin, ["New"])).to eq(["New"])
    end
  end
end
