require "rails_helper"

describe "medical forms on events", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:starts) { 5.days.from_now.change(hour: 14) }
  let!(:camp) do
    FactoryBot.create(:event, :published, unit: unit, title: "Summer Camp", requires_rsvp: true, medical_forms_required: true,
      starts_at: starts, ends_at: starts + 4.days)
  end
  let!(:campout) do
    FactoryBot.create(:event, :published, unit: unit, title: "Campout", requires_rsvp: true, medical_forms_required: true,
      starts_at: starts, ends_at: starts + 1.day)
  end

  before { login_as(admin.user, scope: :user) }

  it "shows the forms each event needs on the Events list" do
    get list_unit_events_path(unit)
    expect(response.body).to include("Attendees need medical forms ABC")
    expect(response.body).to include("Attendees need medical forms AB\"")
  end

  describe "the notice on the event page" do
    def notice(event)
      get unit_event_path(unit, event)
      Nokogiri::HTML(response.body)
    end

    it "is in the RSVP box, and says which forms" do
      expect(notice(camp).at_css("#rsvp_section #medical_forms_required").text).to include("MED FORMS A, B and C are required.")
      expect(notice(campout).at_css("#rsvp_section #medical_forms_required").text).to include("MED FORMS A and B are required.")
      expect(response.body).not_to include("Attendees need medical forms")
    end

    it "stands by itself for an event without RSVPs" do
      camp.update!(requires_rsvp: false)
      page = notice(camp)
      expect(page.at_css("#rsvp_section")).to be_nil
      expect(page.css("#medical_forms_required").size).to eq(1)
    end

    it "isn't there when no forms are needed, or the event is cancelled or over" do
      camp.update!(status: :cancelled)
      expect(notice(camp).at_css("#medical_forms_required")).to be_nil

      campout.update!(medical_forms_required: false)
      expect(notice(campout).at_css("#medical_forms_required")).to be_nil

      campout.update!(medical_forms_required: true, starts_at: 5.days.ago, ends_at: 4.days.ago)
      expect(notice(campout).at_css("#medical_forms_required")).to be_nil
    end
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
