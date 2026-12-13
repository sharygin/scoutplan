# frozen_string_literal: true

require "rails_helper"

describe "My RSVPs", type: :feature do
  before do
    @admin = FactoryBot.create(:unit_membership, :admin)
    @unit = @admin.unit
    login_as(@admin.user, scope: :user)
  end

  it "visits the My RSVPs page" do
    path = unit_my_rsvps_path(@unit)
    visit path
    expect(page).to have_current_path(path)
  end

  it "lists events awaiting an RSVP with buttons that open the event's RSVP panel" do
    event = FactoryBot.create(:event, :requires_rsvp, :published, unit: @unit, starts_at: 3.days.from_now)
    visit unit_my_rsvps_path(@unit)
    expect(page).to have_content(event.title)
    expect(page).to have_link(href: unit_event_path(@unit, event, variation: "rsvp"))
  end
end
