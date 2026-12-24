# frozen_string_literal: true

require "rails_helper"

# The whole event row opens the event, but the links inside it have their own destinations
describe "links inside an event row", type: :feature, js: true do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let!(:event) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit,
      starts_at: 10.days.from_now, ends_at: 11.days.from_now)
  end

  before do
    login_as(admin.user, scope: :user)
    visit list_unit_events_path(unit)
  end

  it "opens the dashboard without also visiting the event" do
    page.execute_script(<<~JS)
      window.visits = []
      document.addEventListener("turbo:before-visit", (event) => window.visits.push(event.detail.url))
    JS
    find("#organize_event_#{event.id}_link").click

    expect(page).to have_css("[role=dialog]")
    expect(page.evaluate_script("window.visits")).to be_empty
  end

  it "still opens the event from elsewhere in the row" do
    find("#event_#{event.id} h3").click

    expect(page).to have_current_path(unit_event_path(unit, event))
  end
end
