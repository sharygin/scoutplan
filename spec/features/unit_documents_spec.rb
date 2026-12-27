# frozen_string_literal: true

require "rails_helper"

describe "unit documents", type: :feature, js: true do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }

  before { login_as(admin.user, scope: :user) }

  def document(title, tags = [], **details)
    FactoryBot.create(:document, documentable: unit, title: title, document_tag_list: tags, **details)
  end

  def shown
    page.all("#library_documents li h3 a").map(&:text)
  end

  def open_menu(choice)
    find("button[aria-label='Document options']").click
    find(".dropdown-menu", text: "Edit documents")
    case choice
    when :edit then click_button "Edit documents"
    when :share then click_button "Share documents"
    else find("label", text: "Show inactive documents").click
    end
  end

  # A file of these contents to choose in the upload window
  def file(name, content)
    @folder ||= Dir.mktmpdir
    File.join(@folder, name).tap { |path| File.write(path, content) }
  end

  after { FileUtils.remove_entry(@folder) if @folder }

  def choose(*files)
    # The button opens the browser's own file picker, which Capybara can't drive
    expect(page).to have_button("Choose files")
    page.execute_script("document.getElementById('document_files').hidden = false")
    attach_file("document_files", files)
    page.execute_script("document.getElementById('document_files').hidden = true")
    expect(page).to have_no_text("Checking for duplicates…")
  end

  it "uploads several files, each with its own settings" do
    unit.unit_tags.create!(name: "Camping")
    visit unit_documents_path(unit)
    click_link "Upload"
    expect(page).to have_button("Choose files")
    expect(page).to have_no_button("Upload", exact: true)
    choose file("Permission.Slip v2.txt", "one"), file("Notes.txt", "two")
    slip, notes = page.all("[data-card]").to_a
    expect(slip.find("[data-title-field]").value).to eq("Permission.Slip v2")

    slip.find("[data-title-field]").set("a" * 101)
    expect(slip).to have_text("This title is too long.")
    expect(page).to have_button("Upload", disabled: true)
    slip.find("[data-title-field]").set("Permission Slip")

    slip.find("label", text: "Adults only").click
    page.execute_script("arguments[0].value = '2031-01-15'", slip.find("[data-expires-on]"))
    slip.find("summary", text: "Add a tag").click
    slip.find("label", text: "Camping").click
    slip.find("[data-searchable-list-target=searchField]").set("Forms")
    slip.find("button", text: "Create").click
    expect(slip).to have_css(".rail-chip", text: "Forms")
    slip.find("[data-title-field]").click
    click_button "Use these settings for all files"
    expect(notes).to have_css(".rail-chip", text: "Forms")
    notes.find("label", text: "Adults only").click

    click_button "Upload"
    expect(page).to have_text("2 documents uploaded.")
    expect(shown).to eq(["Notes", "Permission Slip"])
    documents = unit.documents.by_title
    expect(documents.map(&:adults_only)).to eq([false, true])
    expect(documents.map(&:expires_on).uniq).to eq([Date.new(2031, 1, 15)])
    expect(documents.map { |doc| doc.document_tags.map(&:name).sort }).to all(eq(%w[Camping Forms]))
  end

  it "holds back duplicates and files that are too large until they're removed" do
    stub_const("DocumentUpload::SIZE_LIMIT", 20)
    document("Handbook")
    visit unit_documents_path(unit)
    click_link "Upload"
    choose file("copy.txt", "Handbook"), file("big.mov", "a" * 21), file("map.txt", "Map"), file("map2.txt", "Map")
    expect(page).to have_text("This appears to be a duplicate of an existing file: “Handbook”.")
    expect(page).to have_text("This file is too large. The limit is 100 MB.")
    expect(page).to have_text("This is the same as another file you chose: “map”.")
    expect(page).to have_button("Upload", disabled: true)

    # without the first of the two, the other is fine
    ["copy.txt", "big.mov", "map.txt"].each { |name| find("button[aria-label='Remove #{name}']", visible: :all).trigger("click") }
    expect(page).to have_field(with: "map2")
    click_button "Upload"
    expect(page).to have_text("1 document uploaded.")
    expect(unit.documents.map(&:title)).to contain_exactly("Handbook", "map2")
  end

  it "keeps a file that failed, to try again" do
    visit unit_documents_path(unit)
    click_link "Upload"
    choose file("a.txt", "a"), file("b.txt", "b")
    allow_any_instance_of(DocumentUpload).to receive(:save).and_wrap_original do |save|
      raise "Storage is down" if unit.documents.exists?
      save.call
    end
    click_button "Upload"
    expect(page).to have_text("This file couldn't be uploaded.")
    expect(page).to have_css("[data-card]", count: 1)
    allow_any_instance_of(DocumentUpload).to receive(:save).and_call_original
    click_button "Upload"
    expect(page).to have_text("2 documents uploaded.")
  end

  it "filters by tag, search and inactive, and ticks only what's shown" do
    document("Winter Menu", ["Camping"])
    document("Gear List", ["Camping", "Packing"])
    document("Handbook")
    document("Old Flyer", ["Fundraising"], expires_on: Date.current - 2)
    visit unit_documents_path(unit)
    expect(page).to have_button("Camping 2")
    expect(shown).to eq(["Gear List", "Handbook", "Winter Menu"])
    expect(page).to have_no_button("Fundraising", exact: false)

    click_button "Camping 2"
    expect(shown).to eq(["Gear List", "Winter Menu"])
    open_menu(:edit)
    find("[data-document-library-target=selectAll]").click
    expect(page).to have_button("Edit 2 documents")
    click_button "Clear"
    fill_in "document_search", with: "menu"
    expect(shown).to eq(["Winter Menu"])
    fill_in "document_search", with: ""
    click_button "Camping 2"
    expect(shown).to eq(["Gear List", "Handbook", "Winter Menu"])

    open_menu(:inactive)
    expect(page).to have_button("Fundraising 1")
    expect(shown).to include("Old Flyer")
  end

  it "edits one document, making a new tag for it" do
    document("Handbook")
    visit unit_documents_path(unit)
    open_menu(:edit)
    find("#library_documents li").click
    click_button "Edit document"
    within("#edit_document") do
      fill_in "document_title", with: "Troop Handbook"
      find("label", text: "Adults only").click
      find("summary", text: "Add a tag").click
      fill_in "Search tags", with: "New families"
      find("button", text: "Create").click
      expect(page).to have_css(".rail-chip", text: "New families")
      click_button "Save changes"
    end

    expect(page).to have_css("#library_documents", text: "Troop Handbook")
    expect(page).to have_css("#library_documents li", text: "New families")
    expect(unit.documents.sole).to have_attributes(title: "Troop Handbook", adults_only: true)
    # the list is redrawn in place
    expect(page).to have_button("New families 1")
  end

  it "edits and deletes several" do
    document("Handbook", ["Old"])
    document("Map")
    visit unit_documents_path(unit)
    open_menu(:edit)
    find("[data-document-library-target=selectAll]").click
    click_button "Edit 2 documents"
    expect(page).to have_css("h2", text: "Edit 2 documents")
    find("label", text: "On a date…").click
    page.execute_script("document.getElementById('expires_on').value = '2031-01-15'")
    click_button "Save changes"
    expect(page).to have_text("2 documents updated.")
    expect(unit.documents.map(&:expires_on).uniq).to eq([Date.new(2031, 1, 15)])

    open_menu(:edit)
    find("[data-document-library-target=selectAll]").click
    click_button "Edit 2 documents"
    accept_confirm { click_button "Delete 2 documents…" }
    expect(page).to have_text("No documents yet.")
    expect(unit.documents.reload).to be_empty
  end

  it "copies links, and writes a message with them" do
    Flipper.enable(:messages)
    recipient = FactoryBot.create(:member, unit: unit)
    handbook = document("Handbook")
    review = document("Board of Review", [], adults_only: true)
    map = document("Map")
    visit unit_documents_path(unit)
    page.execute_script("Object.defineProperty(navigator, 'clipboard', {value: {writeText: async (text) => { window.copied = text }}})")
    open_menu(:share)
    expect(page).to have_button("Copy links", disabled: true)
    find("#library_documents li", text: "Handbook").click
    expect(page).to have_no_text("Includes documents for adults only")
    find("[data-document-library-target=selectAll]").click
    expect(page).to have_text("Includes documents for adults only")
    click_button "Copy links"
    expect(page).to have_button("Copied")
    expect(page.evaluate_script("window.copied")).to match(%r{\ABoard of Review\nhttp://[^\n]+/library/#{review.share_token}\n\nHandbook\nhttp})

    # closing it keeps the ticks, and it opens again
    2.times do
      click_button "Write a message"
      expect(page).to have_css("trix-editor li a", text: "Handbook")
      expect(page).to have_field("message_title", with: "Documents")
      first("button[title=Cancel]").click
      expect(page).to have_no_css("trix-editor")
      expect(page).to have_current_path(unit_documents_path(unit))
      expect(page).to have_text("3 selected")
    end

    click_button "Write a message"
    expect(page).to have_css("trix-editor li a", text: "Handbook")
    page.execute_script(<<~JS, recipient.id)
      const field = Object.assign(document.createElement("input"), {type: "hidden", name: "message[message_recipients_keys][]", value: arguments[0]})
      const button = document.getElementById("send_message_button")
      button.form.append(field)
      button.disabled = false
      button.click()
    JS
    expect(page).to have_text("Message sent")
    expect(page).to have_no_button("Copy links")
    expect(unit.messages.sole.body.to_s).to include(review.share_token)
    expect(unit.messages.sole.recipients).to eq([recipient])
    email = MessageMailer.with(message: unit.messages.sole, recipient: recipient).message_notification
    links = [review, handbook, map].map { |doc| "/library/#{doc.share_token}" }
    expect(email.html_part.body.decoded).to include(*links)
    expect(email.text_part.body.decoded).to include("Here are 3 documents", *links)
  end
end
