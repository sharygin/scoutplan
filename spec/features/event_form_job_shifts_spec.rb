# frozen_string_literal: true

require "rails_helper"
require "support/event_plan_helpers"

# Time slots and their jobs on the event form (#101), in the browser
describe "time slots and their jobs on the event form", type: :feature, js: true do
  include EventPlanHelpers

  before do
    going(pat, morning, afternoon)
    going(dana, morning)
    going(sam, morning)
    job("Cashier", morning, confirmed: pat)
    job("Cashier", afternoon)
    login_as(jo.user, scope: :user)
    visit edit_unit_event_path(unit, event)
    page.driver.wait_for_network_idle
  end

  def chips
    all("ul[data-event-jobs-target=list] > li").map { |item| item.first("button").text.squish }
  end

  def shift_chip(name)
    find(".event-shift-item", text: name)
  end

  def remove_shift(name)
    shift_chip(name).find("button").click
  end

  def dialog
    find("dialog[open]")
  end

  def add_shift(name)
    click_button "Add an option"
    within(dialog) { find("input").set(name) && click_button("Save") }
    expect(page).to have_css(".event-shift-item", text: name)
  end

  def save
    find("#accept").click
    expect(page).to have_no_css("#accept")
  end

  it "adds a job to the time slots checked, a new one among them" do
    add_shift "Evening"
    click_button "Add a job"
    within(dialog) do
      expect(all("fieldset label").map(&:text)).to eq(%w[Morning Afternoon Evening])
      expect(all("fieldset input")).to all(be_checked)
      uncheck "Afternoon"
      fill_in "event_job_dialog_name", with: "Setup"
      click_button "Done"
    end
    expect(chips).to eq(["Cashier · 1 Morning, Afternoon", "Setup · 1 Morning, Evening"])
    save

    expect(event.event_jobs.reload.map(&:label)).to contain_exactly("Cashier (Morning)", "Cashier (Afternoon)", "Setup (Morning)", "Setup (Evening)")
  end

  it "makes a job last the whole event when none is checked, keeping its people" do
    click_button "Cashier · 1"
    within(dialog) { uncheck("Morning") && uncheck("Afternoon") && click_button("Done") }
    expect(chips).to eq(["Cashier · 1"])
    expect(page).to have_no_text("will be told")
    save

    expect(plan(pat)).to eq("Morning, Afternoon · Cashier")
  end

  it "says who will be told when a job they're confirmed for is taken off, until it is put back" do
    click_button "Cashier · 1"
    within(dialog) { uncheck("Morning") && click_button("Done") }
    expect(page).to have_text("Pat Smith will be told they're no longer needed for Cashier (Morning) when you save the event.")

    click_button "Cashier · 1"
    within(dialog) { check("Morning") && click_button("Done") }
    expect(page).to have_no_text("will be told")
  end

  it "asks before cancelling a time slot people picked, and does nothing until the event is saved" do
    remove_shift "Morning"
    within(dialog) do
      expect(page).to have_text("Cancel Morning?")
      expect(all("li").map(&:text)).to eq(["1 person who also picked Afternoon keeps it.",
        "2 people who picked only Morning go back to Pending, to answer again.", "Morning's jobs are cancelled too: Cashier."])
      fill_in "shift_cancellation_note", with: "Never mind"
      click_button "Keep Morning"
    end
    expect(chips).to eq(["Cashier · 1 Morning, Afternoon"])

    remove_shift "Morning"
    within(dialog) do
      expect(find("#shift_cancellation_note").value).to eq("")
      fill_in "shift_cancellation_note", with: "No heating before noon"
      click_button "Cancel Morning"
    end
    expect(page).to have_no_css(".event-shift-item", text: "Morning")
    expect(chips).to eq(["Cashier · 1 Afternoon"])
    expect(event.rsvps.count).to eq(3)
    save

    expect(plan(pat)).to eq("Afternoon")
    expect(event.rsvps.reload.size).to eq(1)
    expect(EventShiftCancellationNotifier.last.params[:note]).to eq("No heating before noon")
  end

  it "asks nothing about the last one, whose jobs are then for the whole event" do
    event.rsvps.where(unit_membership: [dana, sam]).destroy_all
    remove_shift "Morning"
    within(dialog) { click_button "Cancel Morning" }
    remove_shift "Afternoon"
    expect(page).to have_no_css("dialog[open]")
    expect(chips).to eq(["Cashier · 1"])
    save

    expect(event.reload.shifts?).to be(false)
    expect(event.rsvps.map(&:unit_membership)).to eq([pat])
    expect(event.event_jobs.map(&:label)).to eq(["Cashier"])
  end

  it "follows a new name" do
    find(".event-shift-display-name", text: "Morning").click
    within(dialog) { find("input").set("9–12") && click_button("Save") }

    expect(chips).to eq(["Cashier · 1 9–12, Afternoon"])
  end
end
