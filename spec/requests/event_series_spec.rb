# frozen_string_literal: true

require "rails_helper"

# Editing, cancelling and extending events that repeat weekly (#79)
describe "a weekly series", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:member) { FactoryBot.create(:member, unit: unit) }
  let(:zone) { Time.find_zone!(unit.time_zone) }
  # Mondays at 7 pm, across the clocks going back on November 7, 2027
  let(:first) do
    unit.events.create!(title: "Meeting", status: :published, requires_rsvp: true, event_category: unit.event_categories.first,
      starts_at: zone.local(2027, 10, 25, 19), ends_at: zone.local(2027, 10, 25, 20, 30), rsvp_closes_at: zone.local(2027, 10, 24),
      description: "<div>Bring water</div>", tag_list: ["wolf"], repeats: "yes", repeats_until: "2027-11-15",
      event_shifts_attributes: [{name: "Setup"}], event_jobs_attributes: [{name: "Driver", needed: 2}])
  end
  let(:events) { first.series.order(:starts_at).to_a }

  before { login_as(admin.user, scope: :user) }

  def starts
    first.series.order(:starts_at).map { |event| event.starts_at.in_time_zone(zone).strftime("%b %-d %H:%M") }
  end

  def save(event, scope, **attributes)
    patch unit_event_path(unit, event), params: {event: {tag_list: event.tag_list}.merge(attributes), series_scope: scope}
  end

  it "copies everything that describes the event to each week" do
    expect(events.size).to eq(4)
    copy = events.last

    expect(copy.description.to_plain_text).to eq("Bring water")
    expect(copy.tag_list).to eq(["wolf"])
    expect(copy.event_shifts.map(&:name)).to eq(["Setup"])
    expect(copy.event_jobs.map { |job| [job.name, job.needed] }).to eq([["Driver", 2]])
    expect(starts.last).to eq("Nov 15 19:00")
    expect(events.map(&:uuid).uniq.size).to eq(4)
  end

  it "knows the whole series from any event in it" do
    expect(events).to all(be_series)
    expect(first.later_in_series.count).to eq(3)
    expect(events[2].later_in_series).to eq([events[3]])
  end

  it "asks which events a change is for, offering the choices that differ" do
    choices = lambda do |event|
      get edit_unit_event_path(unit, event)
      Nokogiri::HTML(response.body).css("dialog [name=series_scope]").map(&:text)
    end

    expect(choices.call(events[0])).to eq(["This event only", "This and the 3 later events"])
    expect(choices.call(events[1])).to eq(["This event only", "This and the 2 later events", "All 4 events in the series"])
    # Enter uses a form's first submit button, which has to be the one that asks
    expect(Nokogiri::HTML(response.body).at_css("form:has(#series_dialog_title) [type=submit]")["id"]).to eq("accept")
    expect(choices.call(events[3])).to eq(["This event only", "All 4 events in the series"])
    expect(choices.call(FactoryBot.create(:event, unit: unit))).to be_empty
  end

  it "changes only this event unless asked" do
    save(events[1], "this", title: "Hike")

    expect(first.series.order(:starts_at).pluck(:title)).to eq(%w[Meeting Hike Meeting Meeting])
  end

  it "changes this and later events, but not earlier ones" do
    save(events[1], "later", title: "Hike", description: "<div>Bring boots</div>", cost_adult: 5, tag_list: ["bear"])

    all = first.series.order(:starts_at)
    expect(all.pluck(:title)).to eq(%w[Meeting Hike Hike Hike])
    expect(all.pluck(:cost_adult)).to eq([0, 5, 5, 5])
    expect(all.map { |event| event.description.to_plain_text }).to eq(["Bring water", "Bring boots", "Bring boots", "Bring boots"])
    expect(all.map(&:tag_list)).to eq([["wolf"], ["bear"], ["bear"], ["bear"]])
    expect(flash[:notice]).to eq("Changes saved. 2 other events were updated too.")
  end

  it "changes the whole series when asked" do
    save(events[2], "all", title: "Hike", starts_at_date: "2027-11-09", ends_at_date: "2027-11-09")

    expect(first.series.pluck(:title).uniq).to eq(["Hike"])
    expect(starts).to eq(["Oct 26 19:00", "Nov 2 19:00", "Nov 9 19:00", "Nov 16 19:00"])
  end

  describe "the cover photo" do
    let(:red) { Rack::Test::UploadedFile.new(StringIO.new("red"), "image/png", original_filename: "red.png") }
    let(:blue) { Rack::Test::UploadedFile.new(StringIO.new("blue"), "image/png", original_filename: "blue.png") }

    def photos
      Event.where(id: events.map(&:id)).order(:starts_at).map { |event| event.cover_photo.attached? ? event.cover_photo.download : nil }
    end

    it "is given to every week of a new series" do
      post unit_events_path(unit), params: {event: {title: "Hike", event_category_id: unit.event_categories.first.id, cover_photo: red,
                                                    starts_at_date: "2027-03-01", starts_at_time: "19:00", ends_at_date: "2027-03-01", ends_at_time: "20:00", repeats: "yes", repeats_until: "2027-03-15"}}

      hikes = unit.events.where(title: "Hike")
      expect(hikes.map { |event| event.cover_photo.download }).to eq(%w[red red red])
    end

    it "changes on the events asked for, but not where one has its own" do
      events[3].cover_photo.attach(io: StringIO.new("blue"), filename: "blue.png", content_type: "image/png")
      save(events[0], "later", cover_photo: red)
      expect(photos).to eq(%w[red red red blue])

      save(events[1], "this", cover_photo: blue)
      perform_enqueued_jobs
      expect(photos).to eq(%w[red blue red blue])
    end

    it "is removed from one event without the others losing it" do
      save(events[0], "later", cover_photo: red)
      patch unit_event_path(unit, events[1]), params: {event: {title: "Meeting"}, remove_cover_photo: "1", series_scope: "this"}
      perform_enqueued_jobs
      expect(photos).to eq(["red", nil, "red", "red"])

      patch unit_event_path(unit, events[2]), params: {event: {title: "Meeting"}, remove_cover_photo: "1", series_scope: "later"}
      perform_enqueued_jobs
      expect(photos).to eq(["red", nil, nil, nil])
    end
  end

  it "moves later events by the same amount, by the clock, with their RSVP closing dates" do
    save(events[0], "later", starts_at_date: "2027-10-26", starts_at_time: "18:30", ends_at_date: "2027-10-26", ends_at_time: "20:00",
      rsvp_closes_at: "2027-10-25")

    expect(starts).to eq(["Oct 26 18:30", "Nov 2 18:30", "Nov 9 18:30", "Nov 16 18:30"])
    last = events.last.reload
    expect(last.ends_at.in_time_zone(zone).strftime("%b %-d %H:%M")).to eq("Nov 16 20:00")
    expect(last.rsvp_closes_at.in_time_zone(zone).to_date).to eq(Date.new(2027, 11, 15))
  end

  it "leaves what was changed on a later event itself, and says so" do
    events[2].update!(title: "Party", starts_at: zone.local(2027, 11, 10, 19), ends_at: zone.local(2027, 11, 10, 21))
    save(events[0], "later", title: "Hike", starts_at_date: "2027-10-26", ends_at_date: "2027-10-26", cost_youth: 3)

    expect(starts).to eq(["Oct 26 19:00", "Nov 2 19:00", "Nov 10 19:00", "Nov 16 19:00"])
    expect(first.series.order(:starts_at).pluck(:title)).to eq(%w[Hike Hike Party Hike])
    expect(events[2].reload.cost_youth).to eq(3)
    expect(flash[:notice]).to eq("Changes saved. 3 other events were updated too. Nov 10 kept details of its own.")
  end

  it "keeps RSVPs and job volunteers on later events" do
    events[1].rsvps.create!(unit_membership: member, respondent: member, response: :accepted)
    signup = events[1].event_jobs.first.signups.create!(unit_membership: member)
    job = first.event_jobs.first
    save(first, "later", starts_at_date: "2027-10-26", ends_at_date: "2027-10-26", event_jobs_attributes: [{id: job.id, name: "Driver", needed: 3}])

    expect(events[1].rsvps.reload.map(&:response)).to eq(["accepted"])
    expect(signup.reload.event_job.needed).to eq(3)
  end

  it "adds and removes jobs and time slots, locations and organizers" do
    place = FactoryBot.create(:location, unit: unit)
    save(first, "later",
      event_shifts_attributes: {"0" => {id: first.event_shifts.first.id, _destroy: "1"}, "1" => {name: "Cleanup"}},
      event_jobs_attributes: [{name: "Cook", needed: 1}],
      event_locations_attributes: [{location_type: "arrival", location_id: place.id}],
      event_organizer_unit_membership_ids: [member.id])

    last = Event.find(events.last.id)
    expect(last.event_shifts.map(&:name)).to eq(["Cleanup"])
    expect(last.event_jobs.map(&:name)).to contain_exactly("Driver", "Cook")
    expect(last.event_locations.map(&:location)).to eq([place])
    expect(last.organizer_members).to eq([member])
  end

  it "tells a new organizer once, not for every week" do
    events
    expect { save(first, "later", event_organizer_unit_membership_ids: [member.id]) }
      .to change { EventOrganizerAssignmentNotifier.count }.by(1)
  end

  it "doesn't let the organizer of one event change the rest" do
    events[0].event_organizers.create!(unit_membership: member)
    login_as(member.user, scope: :user)
    save(events[0], "later", title: "Hike", repeats: "yes", repeats_until: "2027-12-20")

    expect(first.series.order(:starts_at).pluck(:title)).to eq(%w[Hike Meeting Meeting Meeting])
  end

  it "adds weeks after the last event, whichever one is edited" do
    save(events[1], "this", repeats: "yes", repeats_until: "2027-11-29")

    expect(starts.last(3)).to eq(["Nov 15 19:00", "Nov 22 19:00", "Nov 29 19:00"])
    expect(events[1].series.count).to eq(6)
    expect(flash[:notice]).to eq("Changes saved. 2 weeks were added.")
  end

  it "makes an event on its own repeat" do
    single = FactoryBot.create(:event, :published, unit: unit, starts_at: zone.local(2027, 3, 1, 19), ends_at: zone.local(2027, 3, 1, 20))
    save(single, nil, repeats: "yes", repeats_until: "2027-03-22")

    expect(single.series.count).to eq(4)
    expect(single.series.last.event_locations.count).to eq(1)
  end

  describe "cancelling" do
    it "offers the later events from the first one, and not from the last" do
      get unit_event_cancel_path(unit, first)
      expect(response.body).to include("This and the 3 later events")

      get unit_event_cancel_path(unit, events.last)
      expect(response.body).not_to include("part of a series")
    end

    it "deletes this and later events" do
      events
      expect { post unit_event_cancellations_path(unit, events[1]), params: {event_cancellation: {disposition: "delete", cancel_series: "true"}} }
        .to change { unit.events.count }.by(-3)
      expect(Event.exists?(first.id)).to be(true)
    end

    it "tells those going to any of the events, saying how many" do
      events[2].rsvps.create!(unit_membership: member, respondent: member, response: :accepted)
      post unit_event_cancellations_path(unit, events[1]),
        params: {event_cancellation: {disposition: "cancel", cancel_series: "true", message_audience: "acceptors"}}

      expect(events.map { |event| event.reload.status }).to eq(%w[published cancelled cancelled cancelled])
      expect(EventCancellationNotifier.last.notifications.map(&:recipient)).to eq([member])
      mail = EventMailer.with(EventCancellationNotifier.last.params.merge(recipient: member)).cancellation_email
      expect(mail.text_part.decoded).to include("Meeting on Monday, November 1 and the 2 events after it in the series have been cancelled.")
    end
  end
end
