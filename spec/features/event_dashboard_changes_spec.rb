# frozen_string_literal: true

require "rails_helper"

# Moving names on the event dashboard and saving them (#29), in the browser
describe "moving names on the event dashboard", type: :feature, js: true do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit,
      starts_at: 5.days.from_now, ends_at: 5.days.from_now + 8.hours, rsvp_closes_at: 3.days.from_now)
  end
  let!(:jo) { FactoryBot.create(:member, unit: unit) }
  let!(:eli) { FactoryBot.create(:member, unit: unit) }

  before do
    unit.settings(:communication).update!(rsvp_confirmation: "true")
    [jo, eli].zip(%w[Jo Eli]).each { |member, name| member.user.update!(first_name: name, last_name: "Alvarez", nickname: nil) }
    event.event_jobs.create!(name: "Driver", needed: 1)
    login_as(admin.user, scope: :user)
    visit dashboard_unit_event_path(unit, event)
    page.driver.wait_for_network_idle # the scripts have to be running before anything is dragged
  end

  def drag(member, column)
    page.execute_script(<<~JS, member.id, column)
      const name = document.querySelector(`.member-item[data-member-id="${arguments[0]}"] a`)
      const list = document.getElementById(arguments[1])
      const data = new DataTransfer()
      const fire = (target, type) => target.dispatchEvent(new DragEvent(type, { bubbles: true, cancelable: true, dataTransfer: data }))
      fire(name, "dragstart"); fire(list, "dragover"); fire(list, "drop"); fire(name, "dragend")
    JS
  end

  it "keeps moves until they are saved, each in turn" do
    drag(jo, "rsvps_accepted_column")
    drag(eli, "rsvps_declined_column")
    expect(page).to have_text("2 unsaved changes")
    expect(page).to have_css("#rsvps_accepted .unsaved", text: "Jo Alvarez")
    expect(event.rsvps.count).to eq(0)

    click_button "Put Eli Alvarez back"
    expect(page).to have_text("1 unsaved change")
    uncheck "Send a confirmation to Jo"
    click_button "Save changes"

    expect(page).to have_no_text("unsaved change")
    expect(page).to have_css("#rsvps_accepted", text: "Jo Alvarez")
    expect(event.rsvps.map { |rsvp| [rsvp.unit_membership, rsvp.response] }).to eq([[jo, "accepted"]])
    expect(Noticed::Event.count).to eq(0)
  end

  it "asks before closing over them, and forgets them with Cancel" do
    drag(jo, "rsvps_accepted_column")
    expect(page).to have_text("1 unsaved change")
    dismiss_confirm("You have unsaved changes on this dashboard") { find("a[title=Close]").click }
    expect(page).to have_text("1 unsaved change")

    click_button "Cancel"
    expect(page).to have_no_text("unsaved change")
    expect(page).to have_css("#members_active_column", text: "Jo Alvarez", visible: :all)
    find("a[title=Close]").click
    expect(page).to have_current_path(unit_event_path(unit, event))
  end

  it "assigns a job once saved" do
    find("label[for=dashboard_jobs]").click unless page.has_css?("#event_jobs_dashboard", wait: 0)
    find("#event_jobs_dashboard label", text: "Assign").click
    find("#event_jobs_dashboard select").select("Eli Alvarez")
    click_button "Assign"
    expect(page).to have_text("1 unsaved change")
    expect(EventJobSignup.count).to eq(0)

    click_button "Save changes"
    expect(page).to have_no_text("unsaved change")
    expect(EventJobSignup.confirmed.map(&:unit_membership)).to eq([eli])
  end

  it "keeps them when a family's RSVPs are saved on top" do
    drag(jo, "rsvps_accepted_column")
    expect(page).to have_text("1 unsaved change")
    click_link "Eli Alvarez"
    within("#modal_2") do
      find("label", text: /Going/i, match: :first).click
      click_button "Send Your RSVP"
    end
    expect(page).to have_no_css("#modal_2 .modal-dialog")
    expect(page).to have_css("#rsvps_accepted .unsaved", text: "Jo Alvarez")
    expect(page).to have_css("#rsvps_accepted .member-item:not(.unsaved)", text: "Eli Alvarez")
  end
end
