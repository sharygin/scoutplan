# frozen_string_literal: true

require "rails_helper"

# The Events list marks the events the signed-in member organizes (#68)
describe "the organizer badge on the Events list", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit) }
  let(:member) { FactoryBot.create(:member, unit: unit) }
  let!(:campout) do
    FactoryBot.create(:event, :published, unit: unit, title: "Spring Campout",
      starts_at: 3.days.from_now, ends_at: 4.days.from_now)
  end
  let!(:meeting) do
    FactoryBot.create(:event, :published, unit: unit, title: "Troop Meeting",
      starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)
  end

  before { campout.event_organizers.create!(unit_membership: organizer) }

  def row_text(event)
    Nokogiri::HTML(response.body).at_css("##{ActionView::RecordIdentifier.dom_id(event)}").text
  end

  it "shows on the events the member organizes" do
    login_as(organizer.user, scope: :user)
    get list_unit_events_path(unit)

    expect(row_text(campout)).to include("Organizer")
    expect(row_text(meeting)).not_to include("Organizer")
  end

  it "doesn't show for a member who organizes nothing" do
    login_as(member.user, scope: :user)
    get list_unit_events_path(unit)

    expect(row_text(campout)).not_to include("Organizer")
  end
end
