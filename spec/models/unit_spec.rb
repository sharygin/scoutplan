# frozen_string_literal: true

require "rails_helper"

RSpec.describe Unit, type: :model do
  it "has a valid base factory" do
    expect(FactoryBot.build(:unit)).to be_valid
  end

  it "has a valid factory with members" do
    expect(FactoryBot.build(:unit_with_members)).to be_valid
  end

  context "callbacks" do
    it "creates default categories" do
      EventCategory.create(name: "Troop Meeting")
      EventCategory.create(name: "Camping")
      EventCategory.create(name: "Court of Honor")

      @category_count = EventCategory.seeds.count

      unit = Unit.create!(name: "Troop 1234", location: "North Kilttown", slug: "troop1234northkilttown")

      # unit = FactoryBot.create(:unit)
      expect(unit.event_categories.count).to eq(@category_count)
    end
  end

  it "generates a valid slug" do
    unit = Unit.new(name: "Troop 1234", location: "North Kilttown")
    unit.save!
    unit.reload
    expect(unit.slug).to be_present
  end

  context "validations" do
    it "requires a name" do
      expect(FactoryBot.build(:unit, name: nil)).not_to be_valid
    end

    it "requires a unique slug" do
      unit = FactoryBot.create(:unit)
      dupe = FactoryBot.build(:unit, slug: unit.slug)
      expect(dupe).not_to be_valid
    end
  end

  context "methods" do
    before do
      @member = FactoryBot.create(:member)
      @unit = @member.unit
      @user = @member.user
    end

    it "finds a membership for a user" do
      expect(@unit.membership_for(@user)).to eq(@member)
    end

    it "renders a short name correctly" do
      @unit.name = "Troop 123"
      expect(@unit.short_name).to eq("T123")
    end
  end

  describe "remove_logo" do
    let(:unit) { FactoryBot.create(:unit) }
    let(:logo) { { io: File.open(Rails.root.join("spec/fixtures/files/cover.png")), filename: "cover.png" } }

    before { unit.logo.attach(**logo) }

    it "removes the logo when saved with remove_logo" do
      unit.update!(remove_logo: true)
      expect(unit.reload.logo).not_to be_attached
    end

    it "keeps the logo otherwise" do
      unit.update!(name: "Renamed")
      expect(unit.reload.logo).to be_attached
    end

    it "removes the logo even if a new one was chosen in the same update" do
      new_logo = { io: File.open(Rails.root.join("spec/fixtures/files/cover.png")), filename: "new.png" }
      unit.update!(logo: new_logo, remove_logo: true)
      expect(unit.reload.logo).not_to be_attached
    end
  end
end
