# frozen_string_literal: true

require "rails_helper"

describe "main menu", type: :feature, js: true do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }

  before do
    12.times { |i| FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, starts_at: (i + 1).weeks.from_now, ends_at: (i + 1).weeks.from_now + 2.hours) }
    login_as admin.user, scope: :user
  end

  after { page.current_window.resize_to(1200, 800) }

  def visit_at(width, path = list_unit_events_path(unit))
    page.current_window.resize_to(width, 800)
    visit path
  end

  def menu_width = page.evaluate_script("document.querySelector('.main-menu').getBoundingClientRect().width")

  def scroll_main(top) = page.execute_script("document.querySelector('main').scrollTop = #{top}")

  def scrolled = page.evaluate_script("document.querySelector('main').scrollTop")

  it "collapses to a strip of icons on a desktop, and opens again" do
    visit_at(1200)
    expect(page).to have_css("body.sidebar-open")
    expect(page).to have_css(".main-menu .nav-unit", text: unit.name)

    find(".main-menu .nav-icon-button[title='#{I18n.t("main_nav.toggle")}']").click
    expect(page).to have_no_css(".main-menu .nav-unit")
    expect(page).to have_css(".main-menu .nav-link", minimum: 3)
    sleep 0.3
    expect(menu_width).to eq(56)

    find(".main-menu .nav-icon-button[title='#{I18n.t("main_nav.toggle")}']").click
    expect(page).to have_css(".main-menu .nav-unit")
  end

  it "starts as the strip on a tablet, whose icons lead somewhere" do
    visit_at(820)
    expect(page).to have_no_css("body.sidebar-open")
    expect(page).to have_no_css("#phone_nav")

    find(".main-menu .nav-link[data-sidebar-class='unit-memberships']").click
    expect(page).to have_css("h1", text: I18n.t("members.index.page_title"))
    expect(page).to have_css("body.unit-memberships:not(.events)")
  end

  it "keeps the account menu, with the member's other units, behind their initials" do
    FactoryBot.create(:member, unit: FactoryBot.create(:unit, name: "Crew 77"), user: admin.user)
    visit_at(820)

    find(".main-menu .nav-account summary").click
    expect(page).to have_button(I18n.t("global.sign_out"))
    expect(page).to have_link("Crew 77")

    find(".event-filter-scroller").click
    expect(page).to have_no_button(I18n.t("global.sign_out"))
  end

  it "drops down from a bar at the top on a phone" do
    visit_at(390)
    expect(page).to have_no_css(".main-menu")
    expect(page).to have_no_css("#phone_menu")

    click_button I18n.t("main_nav.menu")
    within("#phone_menu") { click_link I18n.t("main_nav.members") }

    expect(page).to have_css("h1", text: I18n.t("members.index.page_title"))
    expect(page).to have_no_css("#phone_menu")
  end

  it "closes the phone menu on Escape or a click elsewhere" do
    visit_at(390)
    click_button I18n.t("main_nav.menu")
    expect(page).to have_css("#phone_menu")
    page.driver.browser.keyboard.type(:escape)
    expect(page).to have_no_css("#phone_menu")

    click_button I18n.t("main_nav.menu")
    page.execute_script("document.querySelector('#events_list').dispatchEvent(new MouseEvent('click', { bubbles: true }))")
    expect(page).to have_no_css("#phone_menu")
  end

  it "offers the way back to the top of a long page on a phone" do
    visit_at(390)
    expect(page).to have_no_button(I18n.t("main_nav.back_to_top"))

    scroll_main(1500)
    click_button I18n.t("main_nav.back_to_top")

    expect(page).to have_no_button(I18n.t("main_nav.back_to_top"))
    expect(scrolled).to be < 800
  end

  it "starts a new page at its top" do
    visit_at(820)
    scroll_main(1500)
    find(".main-menu .nav-link[data-sidebar-class='settings']").click

    expect(page).to have_content("Unit Setup")
    expect(scrolled).to eq(0)
  end

  it "keeps only the Schedule's filters pinned on a phone" do
    visit_at(390)
    scroll_main(1000)

    tops = page.evaluate_script("['main h1', '.event-filter-scroller'].map((s) => document.querySelector(s).getBoundingClientRect().top)")
    expect(tops.first).to be < 0
    expect(tops.last).to be_between(0, 40)
  end

  it "shows the Schedule's RSVP counts whole on a tablet" do
    visit_at(820)

    expect(page.evaluate_script("(() => { const m = document.querySelector('main'); return m.scrollWidth - m.clientWidth })()")).to eq(0)
  end
end
