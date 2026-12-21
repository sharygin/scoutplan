require "rails_helper"

describe "medical forms on events", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:starts) { 5.days.from_now.change(hour: 14) }
  let!(:camp) do
    FactoryBot.create(:event, :published, unit: unit, title: "Summer Camp", medical_forms_required: true,
      starts_at: starts, ends_at: starts + 4.days)
  end
  let!(:campout) do
    FactoryBot.create(:event, :published, unit: unit, title: "Campout", medical_forms_required: true,
      starts_at: starts, ends_at: starts + 1.day)
  end

  before { login_as(admin.user, scope: :user) }

  it "shows the forms each event needs on the Events list" do
    get list_unit_events_path(unit)
    expect(response.body).to include("Attendees need medical forms ABC")
    expect(response.body).to include("Attendees need medical forms AB\"")
  end

  it "shows the chip on the event page" do
    get unit_event_path(unit, camp)
    expect(response.body).to include("Attendees need medical forms ABC")
  end

  it "saves the switch from the event form" do
    patch unit_event_path(unit, campout), params: {event: {medical_forms_required: "false"}}
    expect(campout.reload.medical_forms_required).to be(false)
  end

  it "leaves the weekly digest alone" do
    mail = WeeklyDigestMailer.with(recipient: admin, unit: unit).weekly_digest_notification
    expect(mail.body.encoded).not_to include("medical forms")
    expect(mail.body.encoded).not_to include("Med forms")
  end
end
