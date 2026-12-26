# frozen_string_literal: true

require "rails_helper"

# The note under the event form's Audience, as tags are picked and removed (#61)
describe "An event's audience in its form", type: :feature, js: true do
  it "says who would be asked" do
    admin = FactoryBot.create(:member, :admin)
    unit = admin.unit
    scout = FactoryBot.create(:member, :youth, unit: unit, tag_list: ["Hawk Patrol"])
    MemberRelationship.create!(parent_unit_membership: admin, child_unit_membership: scout)
    unit.unit_tags.create!(name: "Eagle Patrol")
    event = FactoryBot.create(:event, :published, unit: unit, requires_rsvp: true, tag_list: ["Hawk Patrol"])

    login_as(admin.user, scope: :user)
    visit edit_unit_event_path(unit, event)
    note = "#event_audience"
    expect(page).to have_css(note, text: "Asks 1 scout to RSVP and tells their 1 parent.")

    page.execute_script("document.querySelector('#tag_label_hawk_patrol button').click()")
    expect(page).to have_no_css("#{note} *")

    page.execute_script("document.querySelector('#event_tag_eagle_patrol').click()")
    expect(page).to have_css(note, text: "Nobody has this tag, so nobody will be asked to RSVP.")
  end
end
