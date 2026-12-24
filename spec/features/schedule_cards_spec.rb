# frozen_string_literal: true

require "rails_helper"

describe "event cards on the Schedule", type: :feature do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:member) { FactoryBot.create(:member, unit: admin.unit) }
  let(:unit) { admin.unit }
  let!(:campout) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, title: "Winter Campout",
      starts_at: 10.days.from_now, ends_at: 12.days.from_now)
  end
  let!(:meeting) do
    FactoryBot.create(:event, :published, unit: unit, title: "Troop Meeting",
      starts_at: 40.days.from_now, ends_at: 40.days.from_now + 1.hour)
  end

  def visit_as(someone)
    login_as(someone.user, scope: :user)
    visit list_unit_events_path(unit)
  end

  it "groups them under their months" do
    visit_as(member)

    within(".event-month", text: "Winter Campout") do
      expect(page).to have_css("h2", text: campout.starts_at.strftime("%B %Y"))
      expect(page).to have_no_text("Troop Meeting")
    end
  end

  it "shows organizers where RSVPs stand, linked to the dashboard" do
    campout.rsvps.create!(unit_membership: member, respondent: member, response: "accepted")
    visit_as(admin)

    within("#event_#{campout.id}") do
      expect(page).to have_link(href: dashboard_unit_event_path(unit, campout), text: "1 going")
    end
    expect(page).to have_no_link(href: dashboard_unit_event_path(unit, meeting))
  end

  it "offers members an RSVP instead" do
    visit_as(member)

    within("#event_#{campout.id}") do
      expect(page).to have_link(href: new_unit_event_family_rsvp_path(unit, campout))
      expect(page).to have_no_text("going")
    end
  end
end
