require "rails_helper"

RSpec.describe WeeklyDigestMailer, type: :mailer do
  before do
    @event = FactoryBot.create(:event, :published, :requires_rsvp,
                               rsvp_closes_at: 12.hours.from_now,
                               starts_at:      36.hours.from_now,
                               ends_at:        60.hour.from_now,
                               cost_adult:     20.00,
                               cost_youth:     20.00)
    @unit = @event.unit
    @member = FactoryBot.create(:member, unit: @unit)
  end

  describe "RSVP prompt" do
    it "prompts for unresponded events" do
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit).weekly_digest_notification
      expect(mail.html_part.body.decoded).to have_content("Respond Now")
    end

    it "doesn't prompt when events are fully responded" do
      @event.rsvps.create!(unit_membership: @member, response: "accepted", respondent: @member)
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit).weekly_digest_notification
      expect(mail.html_part.body.decoded).not_to have_content("Respond Now")
    end
  end

  describe "payment prompt" do
    before do
      @event.rsvps.create!(unit_membership: @member, response: "accepted", respondent: @member)
    end

    it "prompts for unpaid events" do
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit).weekly_digest_notification
      expect(mail.html_part.body.decoded).to have_content(I18n.t("events.partials.event_row.payment_outstanding"))
    end

    it "doesn't prompt for paid events" do
      @event.payments.create!(unit_membership: @member, amount: 2000, status: "paid")
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit).weekly_digest_notification
      expect(mail.html_part.body.decoded).to have_content(I18n.t("events.partials.event_row.fully_paid"))
    end
  end

  describe "digest note" do
    it "shows the note in the HTML and text parts when one is given" do
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit,
                                     digest_note_html: "<div>Popcorn orders due <strong>Friday</strong></div>")
                               .weekly_digest_notification
      expect(mail.html_part.body.decoded).to include("Popcorn orders due <strong>Friday</strong>")
      expect(mail.text_part.body.decoded).to include("Popcorn orders due Friday")
    end

    it "marks a draft note" do
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit, digest_note_draft: true,
                                     digest_note_html: "<div>Unsaved wording</div>")
                               .weekly_digest_notification
      expect(mail.html_part.body.decoded).to include("DRAFT")
      expect(mail.text_part.body.decoded).to include("[DRAFT]")
    end

    it "renders as before when there's no note" do
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit).weekly_digest_notification
      expect(mail.html_part.body.decoded).not_to include("border-left: 4px solid")
    end
  end

  describe "layout" do
    it "has no unit-name banner and a heading for Upcoming events" do
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit).weekly_digest_notification
      html = mail.html_part.body.decoded
      expect(html).not_to include("This week at")
      expect(html).to include("Upcoming events")
      expect(html).not_to include("Announcements")
      expect(mail.text_part.body.decoded).to include("UPCOMING EVENTS")
    end

    it "starts straight into the note, above Upcoming events" do
      mail = WeeklyDigestMailer.with(recipient: @member, unit: @unit, digest_note_html: "<div>Popcorn</div>")
                               .weekly_digest_notification
      html = mail.html_part.body.decoded
      expect(html).not_to include("Announcements")
      expect(html.index("Popcorn")).to be < html.index("Upcoming events")
      expect(mail.text_part.body.decoded).to start_with("Popcorn")
    end
  end

  describe "time horizon" do
    before do
      @later = FactoryBot.create(:event, :published, unit: @unit, title: "Spring Campout",
                                 starts_at: 20.days.from_now, ends_at: 22.days.from_now)
    end

    def render_html
      WeeklyDigestMailer.with(recipient: @member, unit: @unit).weekly_digest_notification.html_part.body.decoded
    end

    it "covers the next seven days by default" do
      html = render_html
      expect(html).to include(@event.title)
      expect(html).not_to include("Spring Campout")
    end

    it "reaches further when the unit chooses a longer horizon" do
      @unit.settings(:communication).update!(digest_horizon_days: "30")
      expect(render_html).to include("Spring Campout")
    end

    it "lists at most the chosen number of events, soonest first" do
      @unit.settings(:communication).update!(digest_horizon_days: "30", digest_max_events: "1")
      html = render_html
      expect(html).to include(@event.title)
      expect(html).not_to include("Spring Campout")
    end

    it "says so when nothing falls within the horizon" do
      @event.update!(starts_at: 10.days.from_now, ends_at: 11.days.from_now)
      expect(render_html).to include("No events in the next 7 days.")
    end
  end
end
