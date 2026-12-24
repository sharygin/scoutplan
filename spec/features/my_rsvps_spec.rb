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

  it "lists events awaiting an RSVP with a button that opens the RSVP form" do
    event = FactoryBot.create(:event, :requires_rsvp, :published, unit: @unit, starts_at: 3.days.from_now)
    visit unit_my_rsvps_path(@unit)
    expect(page).to have_content(event.title)
    expect(page).to have_link(href: new_unit_event_family_rsvp_path(@unit, event))
  end

  describe "an event row" do
    before do
      @event = FactoryBot.create(:event, :requires_rsvp, :published, unit: @unit, title: "Spring Campout",
                                 starts_at: 3.days.from_now, ends_at: 4.days.from_now)
    end

    it "opens the event and offers a way back to the Schedule" do
      visit unit_my_rsvps_path(@unit)
      card = find("##{ActionView::RecordIdentifier.dom_id(@event, :my_rsvps)}", text: "Spring Campout")
      expect(card["data-clickable-row-url-value"]).to eq(unit_event_path(@unit, @event))
      expect(page).to have_link("Schedule", href: list_unit_events_path(@unit))
    end

    it "asks for a response when the family hasn't answered" do
      visit unit_my_rsvps_path(@unit)
      within("##{ActionView::RecordIdentifier.dom_id(@event, :my_rsvps)}") do
        expect(page).to have_content("No response")
        expect(page).to have_link("Respond Now", href: new_unit_event_family_rsvp_path(@unit, @event))
      end
    end

    it "shows each answer and offers a change once everyone has answered" do
      @event.rsvps.create!(unit_membership: @admin, respondent: @admin, response: "accepted")
      visit unit_my_rsvps_path(@unit)
      within("##{ActionView::RecordIdentifier.dom_id(@event, :my_rsvps)}") do
        expect(page).to have_content("Going")
        expect(page).to have_link("Change", href: new_unit_event_family_rsvp_path(@unit, @event))
        expect(page).not_to have_link("Respond Now")
      end
    end

    it "offers to finish while someone in the family hasn't answered" do
      child = FactoryBot.create(:member, :youth, unit: @unit)
      child.parent_relationships.create!(parent_unit_membership: @admin)
      @event.rsvps.create!(unit_membership: @admin, respondent: @admin, response: "accepted")
      visit unit_my_rsvps_path(@unit)

      expect(page).to have_link("Finish", href: new_unit_event_family_rsvp_path(@unit, @event))
    end

    it "badges confirmed jobs, but not ones only volunteered for" do
      @event.rsvps.create!(unit_membership: @admin, respondent: @admin, response: "accepted")
      @event.event_jobs.create!(name: "Driver").signups.create!(unit_membership: @admin, confirmed_at: Time.current)
      @event.event_jobs.create!(name: "Cook").signups.create!(unit_membership: @admin)
      visit unit_my_rsvps_path(@unit)

      within(".family-member-rsvp") do
        expect(page).to have_content("Driver")
        expect(page).not_to have_content("Cook")
      end
    end

    it "says when RSVPs are closed" do
      @event.update!(rsvp_closes_at: 1.day.ago)
      visit unit_my_rsvps_path(@unit)
      within("##{ActionView::RecordIdentifier.dom_id(@event, :my_rsvps)}") do
        expect(page).to have_content("RSVPs are closed")
        expect(page).not_to have_link("Respond Now")
      end
    end
  end
end
