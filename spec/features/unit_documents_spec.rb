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
    (choice == :edit) ? click_button("Edit documents") : find("label", text: "Show inactive documents").click
  end

  it "uploads a file" do
    visit unit_documents_path(unit)
    expect(page).to have_button("Upload")
    # The button only opens the OS file picker, which Capybara can't drive, so attach to the hidden input itself
    page.execute_script("document.getElementById('upload_document_field').closest('.hidden').classList.remove('hidden')")
    attach_file("upload_document_field", Rails.root.join("spec/support/test_member_import_with_me.csv"))

    expect(page).to have_css("#library_documents", text: "test_member_import_with_me")
    expect(unit.documents.sole.uploader).to eq(admin)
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
end
