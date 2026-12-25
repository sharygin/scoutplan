# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Tag manager", type: :feature, js: true do
  let(:admin) { FactoryBot.create(:member, :admin) }

  it "merges selected tags, and the page can be used afterwards" do
    %w[Hawk Hawks Hikes].each { |name| admin.unit.unit_tags.create!(name: name) }
    login_as(admin.user, scope: :user)
    visit unit_unit_tags_path(admin.unit)

    click_button "Select"
    ["Hawk", "Hawks"].each { |name| find("li label", text: name, exact_text: true, visible: :all).click }
    click_button "Merge"
    within("dialog[open]") { click_button "Merge" }
    expect(page).to have_text("Merged 2 tags into Hawk")

    find("a[aria-label='Edit Hikes']").click
    expect(page).to have_text("Edit tag")
  end
end
