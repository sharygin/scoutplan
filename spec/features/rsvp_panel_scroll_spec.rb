# frozen_string_literal: true

require "rails_helper"

# A family too big for a phone's screen can still reach the whole form
describe "an RSVP panel taller than a phone", type: :feature, js: true do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:event) { FactoryBot.create(:event, :requires_rsvp, :published, unit: unit) }
  let(:browser) { page.driver.browser.page }

  before do
    8.times do
      child = FactoryBot.create(:member, unit: unit, member_type: "youth")
      admin.child_relationships.create!(child_unit_membership: child)
    end
    event.event_rsvps.create!(member: admin, response: "accepted", respondent: admin)
    allow_any_instance_of(EventCategory).to receive(:show_weather?).and_return(false) # no outside requests
    login_as(admin.user, scope: :user)
    browser.command("Emulation.setDeviceMetricsOverride", width: 390, height: 600, deviceScaleFactor: 1, mobile: true)
    browser.command("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
  end

  def swipe_up(from:, by:)
    browser.command("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [{x: 195, y: from}])
    (1..10).each do |step|
      browser.command("Input.dispatchTouchEvent", type: "touchMove", touchPoints: [{x: 195, y: from - by * step / 10.0}])
      sleep 0.02
    end
    browser.command("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
    sleep 0.5
  end

  def top_and_bottom(selector)
    page.evaluate_script("(r => [r.top, r.bottom])(document.querySelector('#{selector}').getBoundingClientRect())")
  end

  def expect_on_screen(selector)
    top, bottom = top_and_bottom(selector)
    expect(top).to be >= 0
    expect(bottom).to be <= 600
  end

  # frame: the event page behind the dashboard has a closed panel of its own
  def expect_to_scroll_inside(frame, submit:)
    title, note, submit = ["h2", "#note", submit].map { |part| "#{frame} [data-rsvp-panel] #{part}" }
    expect_on_screen(title)
    expect_on_screen(submit)
    expect(top_and_bottom(note).last).to be > top_and_bottom(submit).first

    3.times { swipe_up(from: 380, by: 250) }

    expect(top_and_bottom(note).last).to be <= top_and_bottom(submit).first
    expect_on_screen(title)
    expect_on_screen(submit)
    expect(page.evaluate_script("document.querySelector('main').scrollTop")).to eq(0)
  end

  it "scrolls on the dashboard" do
    visit dashboard_unit_event_path(unit, event)
    find("a[data-turbo-frame=modal_2]", text: admin.display_name).trigger("click")
    expect(page).to have_css("#modal_2 [data-rsvp-panel] #accept")
    expect_to_scroll_inside("#modal_2", submit: "#accept")
  end

  it "scrolls on the event page, which scrolls again once it's closed" do
    visit unit_event_path(unit, event)
    find("details:has(#rsvp_popup) summary").trigger("click")
    expect(page).to have_css("[data-rsvp-panel] #rsvp_submit")
    expect_to_scroll_inside("#rsvp_popup", submit: "#rsvp_submit")
    expect(page).to have_css("main", style: {"overflow-y" => "hidden"})

    within("#rsvp_popup") { click_button "Cancel" }
    expect(page).to have_css("main", style: {"overflow-y" => "auto"})
  end

  it "stays in view above the keyboard" do
    visit unit_event_path(unit, event)
    find("details:has(#rsvp_popup) summary").trigger("click")
    expect(page).to have_css("#rsvp_popup #note")
    page.execute_script("document.querySelector('#rsvp_popup section').scrollTop = 9999")
    find("#rsvp_popup #note").click
    expect(page.evaluate_script("document.activeElement.id")).to eq("note")
    # what a phone reports when its keyboard covers the bottom 280 pixels
    page.execute_script(<<~JS)
      Object.defineProperty(visualViewport, "height", {value: 320, configurable: true})
      visualViewport.dispatchEvent(new Event("resize"))
    JS

    submit_top, submit_bottom = top_and_bottom("#rsvp_submit")
    expect(submit_bottom).to be <= 320
    expect(top_and_bottom("#note").last).to be <= submit_top
    expect_on_screen("#rsvp_popup h2")

    page.execute_script("delete visualViewport.height; visualViewport.dispatchEvent(new Event('resize'))")
    expect(top_and_bottom("#rsvp_submit").last).to be > 320
  end
end
