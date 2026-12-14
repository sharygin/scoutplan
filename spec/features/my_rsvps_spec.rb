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
    expect(page).to have_content("Nothing to RSVP for right now.")
  end

  it "is reachable from the Schedule's agenda and month views" do
    visit list_unit_events_path(@unit)
    expect(page).to have_link("My RSVPs", href: unit_my_rsvps_path(@unit))
    visit calendar_redirect_unit_events_path(@unit)
    expect(page).to have_link("My RSVPs", href: unit_my_rsvps_path(@unit))
    click_link "My RSVPs"
    expect(page).to have_current_path(unit_my_rsvps_path(@unit))
  end

  it "shows the button to members who can't create events" do
    member = FactoryBot.create(:member, unit: @unit)
    login_as(member.user, scope: :user)
    visit list_unit_events_path(@unit)
    expect(page).not_to have_link(href: new_unit_event_path(@unit))
    expect(page).to have_link("My RSVPs", href: unit_my_rsvps_path(@unit))
  end

  it "lists events awaiting an RSVP with buttons that open the event's RSVP panel" do
    event = FactoryBot.create(:event, :requires_rsvp, :published, unit: @unit, starts_at: 3.days.from_now)
    visit unit_my_rsvps_path(@unit)
    expect(page).to have_content(event.title)
    expect(page).to have_link(href: unit_event_path(@unit, event, variation: "rsvp"))
  end

  describe "an event row" do
    before do
      @event = FactoryBot.create(:event, :requires_rsvp, :published, unit: @unit, title: "Spring Campout",
                                 starts_at: 3.days.from_now, ends_at: 4.days.from_now)
    end

    it "links the title to the event and offers a way back to the Schedule" do
      visit unit_my_rsvps_path(@unit)
      expect(page).to have_link("Spring Campout", href: unit_event_path(@unit, @event))
      expect(page).to have_link("Schedule", href: list_unit_events_path(@unit))
    end

    it "asks for a response when the family hasn't answered" do
      visit unit_my_rsvps_path(@unit)
      within("##{ActionView::RecordIdentifier.dom_id(@event)}") do
        expect(page).to have_content("No response")
        expect(page).to have_link("Respond Now", href: unit_event_path(@unit, @event, variation: "rsvp"))
      end
    end

    it "shows each answer and offers a change once everyone has answered" do
      @event.rsvps.create!(unit_membership: @admin, respondent: @admin, response: "accepted")
      visit unit_my_rsvps_path(@unit)
      within("##{ActionView::RecordIdentifier.dom_id(@event)}") do
        expect(page).to have_content("Going")
        expect(page).to have_link("Change", href: unit_event_path(@unit, @event, variation: "rsvp"))
        expect(page).not_to have_link("Respond Now")
      end
    end

    it "says when RSVPs are closed" do
      @event.update!(rsvp_closes_at: 1.day.ago)
      visit unit_my_rsvps_path(@unit)
      within("##{ActionView::RecordIdentifier.dom_id(@event)}") do
        expect(page).to have_content("RSVPs are closed")
        expect(page).not_to have_link("Respond Now")
      end
    end
  end
end
