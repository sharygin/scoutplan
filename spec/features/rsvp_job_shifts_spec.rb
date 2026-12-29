# frozen_string_literal: true

require "rails_helper"
require "support/event_plan_helpers"

# Jobs in the RSVP panel follow the time slots picked (#101), in the browser
describe "jobs for time slots in the RSVP panel", type: :feature, js: true do
  include EventPlanHelpers

  def row(name)
    find(".member-rsvp-item", text: name, match: :first)
  end

  it "shows them for the time slots picked, and warns before a confirmed one is given up" do
    going(dana, morning)
    sam
    job("Cashier", morning, confirmed: dana)
    job("Greeter", afternoon)
    login_as(dana.user, scope: :user)
    visit new_unit_event_family_rsvp_path(unit, event)
    page.driver.wait_for_network_idle

    within(row("Dana")) do
      expect(page).to have_text("Cashier")
      expect(page).to have_no_text("Greeter")
      find("label", text: "Afternoon").click
      expect(page).to have_text("Greeter")
      find("label", text: "Morning").click
      expect(page).to have_text("Dana is confirmed as Cashier for Morning. Leaving Morning gives up that job.")
      find("label", text: "Morning").click
      expect(page).to have_no_text("gives up that job")
    end
  end
end
