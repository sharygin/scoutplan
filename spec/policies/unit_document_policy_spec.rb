# frozen_string_literal: true

require "rails_helper"

RSpec.describe UnitDocumentPolicy do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:adult) { FactoryBot.create(:member, unit: unit) }
  let(:youth) { FactoryBot.create(:member, :youth, unit: unit) }
  let!(:open) { document("Handbook") }
  let!(:adults) { document("Board of Review", adults_only: true) }
  let!(:expired) { document("Old Flyer", expires_on: Date.current - 1) }
  let!(:own_expired) { document("Old Map", expires_on: Date.current - 1, uploader: youth) }

  def document(title, **details)
    FactoryBot.create(:document, documentable: unit, title: title, **details)
  end

  def seen_by(member)
    listed = described_class::Scope.new(member, unit.documents).resolve.to_a
    # the list and each document's own page have to agree
    expect(unit.documents.select { |doc| described_class.new(member, doc).show? }).to match_array(listed)
    listed
  end

  it "shows adults-only documents to adults, and expired ones to those who look after them" do
    expect(seen_by(admin)).to contain_exactly(open, adults, expired, own_expired)
    expect(seen_by(adult)).to contain_exactly(open, adults)
    expect(seen_by(youth)).to contain_exactly(open, own_expired)
    expect(described_class::Scope.new(nil, unit.documents).resolve).to be_empty
  end

  it "lets members change their own documents, and admins any" do
    changeable = ->(member) { unit.documents.select { |doc| described_class.new(member, doc).update? } }
    expect(changeable.call(admin).size).to eq(4)
    expect(changeable.call(adult)).to be_empty
    expect(changeable.call(youth)).to contain_exactly(own_expired)
    expect(described_class.new(youth, own_expired).restrict?).to be(false)
    expect(described_class.new(adult, open).restrict?).to be(true)
  end

  it "leaves a deleted member's documents to the admins" do
    youth.destroy!
    expect(own_expired.reload.uploader).to be_nil
    expect(described_class.new(admin, own_expired).update?).to be(true)
  end
end
