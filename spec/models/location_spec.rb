# frozen_string_literal: true

require "rails_helper"

RSpec.describe Location, type: :model do
  it "has a valid factory" do
    expect(FactoryBot.build(:location)).to be_valid
  end

  describe "methods" do
    before do
      @location = FactoryBot.create(:location)
    end

    describe "full_address" do
      it "displays when only name is set" do
        @location.map_name = nil
        @location.address = ""
        @location.phone = nil
        @location.website = nil
        @location.save!
        expect(@location.full_address).to eq(@location.name)
      end

      it "displays when name and address are set" do
        @location.update(map_name: nil)
        expect(@location.full_address).to eq("#{@location.name}, #{@location.address}")
      end
    end
  end

  describe "#map_query" do
    let(:location) do
      FactoryBot.build(:location, name: "Troop hut", map_name: nil, address: "123 Main St, Portland, OR 97201")
    end

    it "searches for the address, not the site name" do
      expect(location.map_query).to eq("123 Main St, Portland, OR 97201")
    end

    it "ignores a blank name on maps, as the form saves it" do
      location.map_name = "  "
      expect(location.map_query).to eq("123 Main St, Portland, OR 97201")
    end

    it "puts the name on maps before the address" do
      location.map_name = "Laurelhurst Park"
      expect(location.map_query).to eq("Laurelhurst Park, 123 Main St, Portland, OR 97201")
    end

    it "uses the name on maps alone when there is no address" do
      location.assign_attributes(map_name: "Laurelhurst Park", address: "")
      expect(location.map_query).to eq("Laurelhurst Park")
    end

    it "falls back to coordinates" do
      location.assign_attributes(address: nil, latitude: 45.52, longitude: -122.63)
      expect(location.map_query).to eq("45.52,-122.63")
    end

    it "uses coordinates kept in the name on maps by older records" do
      location.map_name = "45.52, -122.63"
      expect(location.map_query).to eq("45.52,-122.63")
    end

    it "is nil when only the site name is known" do
      location.address = nil
      expect(location.map_query).to be_nil
      expect(location).not_to be_mappable
    end
  end

  describe "validations" do
    it "requires a title" do
      expect(FactoryBot.build(:location, name: nil)).not_to be_valid
      expect(FactoryBot.build(:location, name: "")).not_to be_valid
    end
  end
end
