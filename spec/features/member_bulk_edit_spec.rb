# frozen_string_literal: true

require "rails_helper"

describe "bulk editing members' tags", type: :feature, js: true do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let!(:scouts) { Array.new(2) { FactoryBot.create(:member, unit: unit, member_type: "youth") } }

  before do
    unit.unit_tags.create!(name: "Eagle Patrol")
    login_as(admin.user, scope: :user)
    visit unit_members_path(unit)
    # the menu that starts it isn't what's tested here
    page.execute_script(<<~JS, scouts.map { |scout| "bulk_member_#{scout.id}" })
      arguments[0].forEach((id) => document.getElementById(id).click())
      document.querySelector("[data-member-bulk-edit-target=editButton]").click()
    JS
    expect(page).to have_css("dialog[open]", text: "Edit 2 members")
  end

  it "adds tags from the shared picker, including a new one" do
    find("summary", text: "Add a tag").click
    find("#tags_popup_2 label", text: "Eagle Patrol").click
    fill_in "Search tags", with: "Den Chief"
    find_field("Search tags").send_keys(:enter)
    expect(page).to have_css("dialog[open]")
    click_button 'Create "Den Chief"'
    expect(page).to have_css("#tag_tag_field_2 .rail-chip", text: "Den Chief")
    find("#bulk_edit_title").click
    expect(page).to have_css("#tag_tag_field_2 .rail-chip", text: "Eagle Patrol")
    click_button "Save changes"

    expect(page).to have_content("2 members updated")
    expect(scouts.map { |scout| scout.reload.tag_list.sort }).to all(eq(["Den Chief", "Eagle Patrol"]))
    expect(unit.unit_tags.pluck(:name)).to contain_exactly("Eagle Patrol", "Den Chief")
  end
end
