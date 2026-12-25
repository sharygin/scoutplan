# frozen_string_literal: true

require "rails_helper"

RSpec.describe UnitTag do
  let(:unit) { FactoryBot.create(:unit) }
  let(:scout) { FactoryBot.create(:member, unit: unit, tag_list: ["Hawk Patrol"]) }
  let(:hike) { FactoryBot.create(:event, unit: unit, tag_list: ["Hawk Patrol", "Backpacking"]) }
  let(:stranger) { FactoryBot.create(:member, tag_list: ["hawk patrol"]) }

  before { [scout, hike, stranger] }

  def tag(name, of: unit)
    of.unit_tags.named(name).first
  end

  def tags_of(thing)
    thing.class.find(thing.id).tag_list
  end

  it "lists each tag a unit uses, once" do
    expect(unit.unit_tags.map(&:name)).to contain_exactly("Hawk Patrol", "Backpacking")
    expect(stranger.unit.unit_tags.count).to eq(1)
  end

  it "keeps a tag that nothing uses any more" do
    Event.find(hike.id).update!(tag_list: [])
    expect(tag("Backpacking")).to be_present
  end

  it "files the tags of an event's documents under the event's unit" do
    document = Document.new(documentable: hike)
    document.document_tag_list.add("Permission slip")
    document.save!
    expect(tag("Permission slip")).to be_present
    expect(described_class.usage(unit)["permission slip"]).to eq("Document" => 1)
  end

  it "renames a tag without touching another unit's" do
    tag("Hawk Patrol").update!(name: "Owl Patrol")
    expect(tags_of(scout)).to eq(["Owl Patrol"])
    expect(tags_of(hike)).to contain_exactly("Owl Patrol", "Backpacking")
    expect(tags_of(stranger).map(&:downcase)).to eq(["hawk patrol"])
  end

  it "changes only the capitals in a tag no other unit has" do
    tag("Backpacking").update!(name: "BACKPACKING")
    expect(tags_of(hike)).to include("BACKPACKING")
  end

  it "renames the tag featured on the document library's home page" do
    unit.settings(:documents).update!(home_layout: [{"type" => "periodical", "tag" => "Backpacking"}].to_yaml)
    tag("Backpacking").update!(name: "Hikes")
    expect(YAML.safe_load(Unit.find(unit.id).settings(:documents).home_layout)).to eq([{"type" => "periodical", "tag" => "Hikes"}])
  end

  it "merges tags, leaving one on whatever had both" do
    tag("Backpacking").update!(color: "teal")
    merged = described_class.merge(unit, unit.unit_tags, "Trail crew")
    expect(unit.unit_tags.reload.map { |tag| [tag.name, tag.color] }).to eq([["Trail crew", "teal"]])
    expect(merged.name).to eq("Trail crew")
    expect([tags_of(hike), tags_of(scout)]).to eq([["Trail crew"], ["Trail crew"]])
    expect(tags_of(stranger).map(&:downcase)).to eq(["hawk patrol"])
  end

  it "changes nothing when merging into a name that isn't allowed" do
    merged = described_class.merge(unit, unit.unit_tags, "One, two")
    expect(merged.errors).to be_present
    expect(unit.unit_tags.reload.count).to eq(2)
    expect(tags_of(hike)).to contain_exactly("Hawk Patrol", "Backpacking")
  end

  it "takes a deleted tag off this unit's things only" do
    tag("Hawk Patrol").destroy!
    expect([tags_of(scout), tags_of(hike)]).to eq([[], ["Backpacking"]])
    expect(tags_of(stranger)).to be_present
  end
end
