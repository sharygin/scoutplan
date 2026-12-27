# frozen_string_literal: true

require "rails_helper"

RSpec.describe Document, type: :model do
  let(:unit) { FactoryBot.create(:unit) }

  def file(name)
    {io: StringIO.new("x"), filename: name}
  end

  it "is titled after its file until told otherwise" do
    expect(unit.documents.create!(file: file("Packing.List v2.pdf")).title).to eq("Packing.List v2")
    expect(unit.documents.create!(file: file("a.pdf"), title: " Winter  Camp ").title).to eq("Winter Camp")
    expect(unit.documents.create!(file: file("#{"a" * 150}.pdf")).title.length).to eq(100)
  end

  it "needs a title of 100 characters or fewer" do
    document = FactoryBot.create(:document, documentable: unit)
    expect(document.update(title: "a" * 101)).to be(false)
    expect(document.update(title: " ")).to be(false)
  end

  it "leaves a long title from before alone while something else changes" do
    document = FactoryBot.create(:document, documentable: unit)
    document.update_column(:title, "a" * 150)
    expect(document.reload.update(adults_only: true)).to be(true)
  end

  it "expires after its date, not on it" do
    today = FactoryBot.create(:document, documentable: unit, expires_on: Date.current)
    yesterday = FactoryBot.create(:document, documentable: unit, expires_on: Date.current - 1)
    never = FactoryBot.create(:document, documentable: unit)
    expect([today, yesterday, never].map(&:expired?)).to eq([false, true, false])
    expect(described_class.active).to contain_exactly(today, never)
  end

  it "downloads under its title, with its file's extension" do
    expect(FactoryBot.create(:document, documentable: unit, title: "Board of Review").download_name.to_s)
      .to eq("Board of Review.txt")
  end
end
