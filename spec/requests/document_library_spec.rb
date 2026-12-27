# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Document library", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:adult) { FactoryBot.create(:member, unit: unit) }
  let(:youth) { FactoryBot.create(:member, :youth, unit: unit) }
  let!(:handbook) { document("Handbook", document_tag_list: ["New families"]) }
  let!(:review) { document("Board of Review", document_tag_list: ["Advancement"], adults_only: true) }
  let!(:map) { document("Trail Map", uploader: youth) }

  def document(title, **details)
    FactoryBot.create(:document, documentable: unit, title: title, **details)
  end

  def as(member)
    login_as(member.user, scope: :user)
  end

  def list_for(member)
    as member
    get unit_documents_path(unit)
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body)
  end

  it "keeps adults-only documents and their tags from youth" do
    page = list_for(youth)
    expect(page.css("li[id^=document_] h3 a").map(&:text)).to eq(["Handbook", "Trail Map"])
    expect(page.css("button[data-tag]").map { |filter| JSON.parse(filter["data-tag"]) }).to eq([nil, "New families", ""])
    expect(response.body).not_to include("Board of Review")
    expect(list_for(adult).css("li[id^=document_]").size).to eq(3)
  end

  it "offers editing only on a member's own documents" do
    expect(list_for(youth).css("[data-editable=true]").map { |box| box["value"] }).to eq([map.id.to_s])
    expect(list_for(adult).css("[data-editable=true], [for=show_inactive_documents]")).to be_empty
    expect(list_for(admin).css("[data-editable=true]").size).to eq(3)
  end

  it "opens one document by itself and several together, leaving out others' documents" do
    as admin
    post edit_selected_unit_documents_path(unit), params: {document_ids: [handbook.id, review.id]}
    expect(response.body).to include("Edit 2 documents", "Remove tags")
    as youth
    post edit_selected_unit_documents_path(unit), params: {document_ids: [handbook.id, map.id]}
    expect(response.body).to include("Edit document", "Trail Map")
    expect(response.body).not_to include("Handbook", "Adults only")
  end

  it "saves a document's details" do
    as admin
    patch unit_document_path(unit, handbook), params: {document: {title: "Troop Handbook", adults_only: "1",
                                                                  expires_on: "2030-05-01", tag_list: ["", "Forms"]}}
    expect(response).to redirect_to(unit_documents_path(unit))
    expect(handbook.reload).to have_attributes(title: "Troop Handbook", adults_only: true, expires_on: Date.new(2030, 5, 1))
    expect(handbook.document_tags.map(&:name)).to eq(["Forms"])
    expect(unit.unit_tags.map(&:name)).to include("Forms")
  end

  it "says what's wrong with a title" do
    as admin
    patch unit_document_path(unit, handbook), params: {document: {title: "a" * 101}}
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Title is too long")
    expect(handbook.reload.title).to eq("Handbook")
  end

  it "lets members change and delete only their own, and youth not hide theirs" do
    as youth
    patch unit_document_path(unit, map), params: {document: {title: "Lake Map", adults_only: "1"}}
    expect(map.reload).to have_attributes(title: "Lake Map", adults_only: false)
    [youth, adult].each do |member|
      as member
      patch unit_document_path(unit, handbook), params: {document: {title: "Mine"}}
      as member
      delete unit_document_path(unit, handbook)
      as member
      post bulk_update_unit_documents_path(unit), params: {document_ids: [handbook.id], expires: "date", expires_on: "2020-01-01"}
      as member
      post bulk_destroy_unit_documents_path(unit), params: {document_ids: [handbook.id]}
    end
    expect(handbook.reload).to have_attributes(title: "Handbook", expires_on: nil)
    as youth
    delete unit_document_path(unit, map)
    expect(unit.documents.reload).to contain_exactly(handbook, review)
  end

  describe "uploading" do
    def upload(content, name: "slip.txt", **details)
      file = Rack::Test::UploadedFile.new(StringIO.new(content), "text/plain", original_filename: name)
      post unit_documents_path(unit), params: {document: details.merge(file: file)}
      response.parsed_body["error"] if response.media_type == "application/json"
    end

    it "is open to any member, but not an inactive one" do
      [youth, adult, FactoryBot.create(:member, :inactive, unit: unit)].each do |member|
        as member
        upload("By #{member.id}", title: "Slip")
      end
      expect(unit.documents.where(title: "Slip").map(&:uploader)).to contain_exactly(youth, adult)
    end

    it "keeps the title and settings, though not a youth's visibility" do
      [adult, youth].each do |member|
        as member
        upload("By #{member.id}", title: "Slip", adults_only: "1", expires_on: "2030-05-01", tag_list: ["", "Forms"])
        expect(response).to have_http_status(:created)
      end
      slips = unit.documents.where(title: "Slip").order(:id)
      expect(slips.map(&:adults_only)).to eq([true, false])
      expect(slips.map(&:expires_on)).to all(eq(Date.new(2030, 5, 1)))
      expect(slips.flat_map { |slip| slip.document_tags.map(&:name) }).to eq(%w[Forms Forms])
    end

    it "refuses an exact copy, naming it only to those who can see it" do
      as adult
      expect(upload("Board of Review")).to include("duplicate of an existing file: “Board of Review”")
      as youth
      expect(upload("Board of Review")).to eq("This file is already in the library. Remove it to continue.")
      post duplicates_unit_documents_path(unit), params: {checksums: [handbook, review].map { |doc| doc.file.checksum } + ["new"]}
      expect(response.parsed_body.values).to contain_exactly(include("“Handbook”"), include("already in the library"))
      expect(unit.documents.count).to eq(3)
    end

    it "lets another unit have the same file" do
      elsewhere = FactoryBot.create(:member)
      as elsewhere
      post unit_documents_path(elsewhere.unit), params: {document: {file: Rack::Test::UploadedFile.new(StringIO.new("Handbook"), "text/plain", original_filename: "a.txt")}}
      expect(response).to have_http_status(:created)
    end

    it "refuses files that are too large, long titles, and anything that isn't a file" do
      stub_const("DocumentUpload::SIZE_LIMIT", 10)
      as adult
      expect(upload("a" * 11)).to include("too large")
      expect(upload("a" * 10, title: "a" * 101)).to include("Title is too long")
      post unit_documents_path(unit), params: {document: {file: handbook.file.signed_id}}
      expect(response.parsed_body["error"]).to include("Choose a file")
      expect(unit.documents.count).to eq(3)
    end
  end

  it "changes several at once, and only what was picked" do
    as admin
    post bulk_update_unit_documents_path(unit), params: {document_ids: [handbook.id, review.id], visibility: "", expires: "date",
                                                         expires_on: "2030-05-01", document: {tag_list: ["", "Forms"]}, remove_tags: ["Advancement"]}
    expect([handbook, review].map { |doc| doc.reload.adults_only }).to eq([false, true])
    expect([handbook, review].map { |doc| doc.document_tags.map(&:name).sort }).to eq([["Forms", "New families"], ["Forms"]])
    expect([handbook, review, map.reload].map(&:expires_on)).to eq([Date.new(2030, 5, 1), Date.new(2030, 5, 1), nil])
    as admin
    post bulk_update_unit_documents_path(unit), params: {document_ids: [handbook.id, review.id], visibility: "everyone", expires: "never"}
    expect([handbook, review].map { |doc| doc.reload.slice(:adults_only, :expires_on).values }).to all(eq([false, nil]))
  end

  it "never touches another unit's documents" do
    elsewhere = FactoryBot.create(:document)
    as admin
    post bulk_destroy_unit_documents_path(unit), params: {document_ids: [elsewhere.id, map.id]}
    expect(Document.where(id: [elsewhere.id, map.id])).to contain_exactly(elsewhere)
  end

  describe "writing a message with documents" do
    before { Flipper.enable(:messages) }

    def composer(member, documents)
      as member
      get new_unit_message_path(unit, document_ids: documents.map(&:id))
      Nokogiri::HTML(response.body)
    end

    it "starts with their links, and a note when one is for adults only" do
      body = composer(admin, [handbook, review]).at_css("input[name='message[body]']")["value"]
      expect(body).to include("Here are 2 documents from our library:", "Board of Review", "http://www.example.com/library/#{handbook.share_token}")
      expect(response.body).to include("Includes documents for adults only")
      page = composer(admin, [handbook])
      expect(page.at_css("input[name='message[title]']")["value"]).to eq("Handbook")
      expect(response.body).not_to include("Includes documents for adults only")
    end

    it "leaves out documents the sender can't see" do
      allow_any_instance_of(MessagePolicy).to receive(:sender?).and_return(true)
      composer(youth, [handbook, review])
      expect(response.body).to include("Handbook")
      expect(response.body).not_to include("Board of Review")
    end

    it "is offered only to those who may send messages" do
      expect(list_for(adult).css("[data-document-library-target=writeButton]")).to be_empty
      expect(list_for(adult).css("[data-document-library-target=copyButton]")).to be_present
      expect(list_for(admin).css("[data-document-library-target=writeButton]")).to be_present
    end
  end

  it "keeps a unit's own home page to what each member may see" do
    unit.settings(:documents).update!(home_layout: [{"type" => "periodical", "tag" => "Advancement"}].to_yaml)
    as adult
    get unit_documents_path(unit)
    expect(response.body).to include("Board of Review", "View all documents")
    as youth
    get unit_documents_path(unit)
    expect(response.body).to include("View all documents")
    expect(response.body).not_to include("Board of Review")
    as youth
    get unit_documents_path(unit, tag: "_all")
    expect(response.body).to include("Library home", "Handbook")
  end
end
