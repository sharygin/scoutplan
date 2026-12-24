require "rails_helper"

RSpec.describe PackingList, type: :model do
  let(:list) { FactoryBot.create(:packing_list, items_text: "Hat\nSocks - Two pairs\nT-shirt") }

  def items
    list.reload.packing_list_items.map { |item| [item.name, item.description] }
  end

  it "has a valid factory" do
    expect(FactoryBot.build(:packing_list)).to be_valid
  end

  it "reads and writes its items as text" do
    expect(items).to eq([["Hat", nil], ["Socks", "Two pairs"], ["T-shirt", nil]])
    expect(list.items_text).to eq("Hat\nSocks - Two pairs\nT-shirt")
  end

  it "keeps the order of the lines when they are moved, added and removed" do
    list.update!(items_text: "T-shirt\nBoots\nHat\nSocks – Wool\nMap")
    expect(items.map(&:first)).to eq(%w[T-shirt Boots Hat Socks Map])

    list.update!(items_text: "Map")
    expect(items).to eq([["Map", nil]])
  end

  it "takes a pasted list with bullets, check boxes and empty lines" do
    list.update!(items_text: "- Hat\r\n\r\n* Gloves\r\n• [ ] Boots\r\n[x] Map\r\n  \r\n")
    expect(items.map(&:first)).to eq(%w[Hat Gloves Boots Map])
  end

  it "leaves the items alone when only the name changes" do
    expect { list.update!(name: "Other") }.not_to change { items }
  end

  it "keeps line breaks in a note that wasn't changed" do
    list.packing_list_items.first.update!(description: "Warm\nNot cotton")
    list.reload.update!(items_text: "Map\n#{list.items_text}")
    expect(items[1]).to eq(["Hat", "Warm\nNot cotton"])
  end
end
