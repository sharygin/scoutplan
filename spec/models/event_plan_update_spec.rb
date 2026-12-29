# frozen_string_literal: true

require "rails_helper"
require "support/event_plan_helpers"

# What an edit to an event's time slots and jobs does to people, and what they're told (#101)
describe EventPlanUpdate do
  include ActiveJob::TestHelper
  include EventPlanHelpers

  def edit(notify: true, note: nil, **attributes)
    update = described_class.new(event, by: jo, notify: notify, note: note)
    event.update!(attributes)
    update.apply!
  end

  def cancel(*shifts, **options)
    edit(event_shifts_attributes: shifts.map { |shift| {id: shift.id, _destroy: "1"} }, **options)
  end

  describe "cancelling a time slot while another is left" do
    it "keeps those who picked another, and sends the rest back to Pending" do
      going(pat, morning, afternoon)
      going(dana, morning)
      job("Cashier", morning, confirmed: pat)
      job("Greeter", afternoon, confirmed: pat)
      job("Driver", confirmed: [pat, dana], needed: 2)

      cancel(morning)

      expect(plan(pat)).to eq("Afternoon (Greeter) · Driver")
      expect(event.rsvps.reload.map(&:unit_membership)).to eq([pat])
      expect(event.event_jobs.reload.map { |job| [job.label, job.confirmed_count] }).to eq([["Greeter (Afternoon)", 1], ["Driver", 1]])
    end

    it "says there is nothing to do to someone still going who had no job there" do
      going(pat, morning, afternoon)

      expect(emails { cancel(morning) }).to eq([["Pat", "[Troop 1234] Wreath Sale: Morning is cancelled, the rest is still on",
        "Hi, Pat, the Morning time slot of this event is cancelled. The rest of the event is still on.\n\n" \
        "You're still going to Afternoon. There's nothing you need to do."]])
    end

    it "tells someone what they lose and what they keep" do
      going(pat, morning, afternoon)
      job("Cashier", morning, confirmed: pat)
      job("Greeter", afternoon, confirmed: pat)
      job("Driver", confirmed: pat)

      expect(emails { cancel(morning) }.first.last).to end_with("Your job as Cashier (Morning) is cancelled with it. " \
        "You're still going to Afternoon, and still on as Greeter (Afternoon) and Driver.")
    end

    it "asks someone who picked nothing else to answer again" do
      going(pat, morning)
      afternoon
      told = emails { cancel(morning) }

      expect(told.first.last).to end_with("It was the only one you'd picked, so you're not down for anything now. " \
        "Please answer again: pick another time slot, or send regrets.")
      expect(ActionMailer::Base.deliveries.last.html_part.body.decoded).to include("Respond Now")
    end

    it "names the jobs of someone who has to answer again" do
      afternoon
      going(pat, morning)
      going(dana, morning)
      job("Cashier", morning, confirmed: pat)
      job("Driver", confirmed: dana)

      expect(emails { cancel(morning) }.map { |name, _, text| [name, text.split("\n\n").last] }).to contain_exactly(
        ["Pat", "It was the only one you'd picked, and your job as Cashier (Morning) is cancelled too. Please answer again: pick another time slot, or send regrets."],
        ["Dana", "It was the only one you'd picked, so you're no longer on as Driver. Please answer again: pick another time slot, or send regrets."]
      )
    end

    it "tells a family in one email, with the organizer's note, and the youth in their own" do
      going(dana, morning, afternoon)
      going(sam, morning)
      job("Cashier", afternoon, confirmed: dana)
      job("Setup", morning, confirmed: sam)
      told = emails { cancel(morning, note: "The lot isn't open <until> noon.") }.to_h { |name, _, text| [name, text.split("\n\n").drop(1)] }

      expect(told).to eq(
        "Dana" => ["Dana is still going to Afternoon, and still on as Cashier (Afternoon).\n" \
          "Sam had picked only Morning, and was on as Setup (Morning). Please answer again for Sam.",
          "“The lot isn't open <until> noon.” – Jo S."],
        "Sam" => ["It was the only one you'd picked, and your job as Setup (Morning) is cancelled too. Please answer again: pick another time slot, or send regrets.",
          "“The lot isn't open <until> noon.” – Jo S."]
      )
      expect(ActionMailer::Base.deliveries.last.html_part.body.decoded).to include("&lt;until&gt;")
    end

    it "sends a youth who can't answer for themselves to a parent" do
      event.update!(allow_youth_rsvps: false)
      afternoon
      going(sam, morning)

      expect(emails { cancel(morning) }.to_h { |name, _, text| [name, text] }["Sam"]).to end_with("Please ask a parent to answer again for you.")
    end

    it "sends them to an organizer once RSVPs are closed" do
      afternoon
      going(sam, morning)
      event.update!(rsvp_closes_at: 2.days.ago)
      told = emails { cancel(morning) }.to_h { |name, _, text| [name, text] }

      expect(told["Sam"]).to end_with("RSVPs are closed, so please tell an organizer if you can come to another time slot.")
      expect(told["Dana"]).to end_with("Sam had picked only Morning. RSVPs are closed, so please tell an organizer if Sam can come to another time slot.")
    end

    it "keeps a youth's RSVP waiting for approval, without asking for it again" do
      rsvp = going(sam, morning, afternoon, by: sam)
      expect(rsvp).to be_accepted_pending

      expect { cancel(morning) }.not_to change(EventRsvpConfirmation, :count)
      expect(rsvp.reload).to have_attributes(response: "accepted_pending", event_shift_ids: [afternoon.id])
    end

    it "speaks of several at once" do
      evening = afternoon && event.event_shifts.create!(name: "Evening")
      going(pat, morning, afternoon)
      going(dana, morning, evening)
      told = emails { cancel(morning, afternoon) }.to_h { |name, subject, text| [name, [subject, text]] }

      expect(told["Pat"].first).to end_with("Wreath Sale: Morning and Afternoon are cancelled, the rest is still on")
      expect(told["Pat"].last).to include("the Morning and Afternoon time slots of this event are cancelled", "They were the only ones you'd picked,")
      expect(told["Dana"].last).to end_with("You're still going to Evening. There's nothing you need to do.")
    end

    it "tells nobody when the organizer says not to, on a draft, or about themselves" do
      afternoon
      going(jo, morning)
      expect(emails { cancel(morning) }).to be_empty

      going(pat, afternoon)
      evening = event.event_shifts.create!(name: "Evening")
      expect(emails { cancel(afternoon, notify: false) }).to be_empty
      expect(event.rsvps.reload).to be_empty

      going(pat, evening)
      event.event_shifts.create!(name: "Night")
      event.update!(status: :draft)
      expect(emails { cancel(evening) }).to be_empty
    end

    it "leaves the record of who came alone once the event has started" do
      afternoon
      going(pat, morning)
      event.update!(starts_at: 1.hour.ago)

      expect(emails { cancel(morning) }).to be_empty
      expect(event.rsvps.reload.map(&:event_shift_ids)).to eq([[]])
    end
  end

  it "turns time slots off with the last one: everyone stays, on the same jobs, and nobody is told" do
    going(pat, morning)
    job("Cashier", morning, confirmed: pat)

    expect(emails { cancel(morning) }).to be_empty
    expect(event.rsvps.reload.map(&:event_shift_ids)).to eq([[]])
    expect(plan(pat)).to eq("Cashier")
  end

  it "keeps those going when all the time slots go at once, with their jobs in one" do
    going(pat, morning)
    going(dana, afternoon)
    first = job("Cashier", morning, confirmed: pat)
    second = job("Cashier", afternoon, confirmed: dana)

    told = emails do
      edit(event_shifts_attributes: [morning, afternoon].map { |shift| {id: shift.id, _destroy: "1"} },
        event_jobs_attributes: [{id: first.id, _destroy: "true", shift_key: morning.id.to_s}, {id: second.id, shift_key: ""}])
    end

    expect(told).to be_empty
    expect(event.event_jobs.reload.map { |job| [job.label, job.confirmed_count] }).to eq([["Cashier", 2]])
  end

  describe "changing jobs" do
    let(:both) { [{name: "Cashier", shift_key: morning.id.to_s}, {name: "Cashier", shift_key: afternoon.id.to_s}] }

    it "puts the people of a job for the whole event on it in the time slots they picked" do
      cashier = job("Cashier", confirmed: []).tap { afternoon }
      going(pat, morning, afternoon)
      going(dana, afternoon)
      [pat, dana].each { |member| cashier.signups.create!(unit_membership: member, confirmed_at: Time.current, confirmed_by: jo) }

      expect(emails { edit(event_jobs_attributes: [both.first.merge(id: cashier.id), both.last]) }).to be_empty
      expect([pat, dana].map { |member| plan(member) }).to eq(["Morning (Cashier), Afternoon (Cashier)", "Afternoon (Cashier)"])
    end

    it "puts them back together for the whole event" do
      going(pat, morning)
      going(dana, afternoon)
      cashiers = [job("Cashier", morning, confirmed: pat), job("Cashier", afternoon, volunteered: dana)]

      expect(emails { edit(event_jobs_attributes: [{id: cashiers.first.id, shift_key: ""}, {id: cashiers.last.id, _destroy: "true"}]) }).to be_empty
      expect([pat, dana].map { |member| plan(member) }).to eq(["Morning · Cashier", "Afternoon · Cashier, volunteered"])
    end

    it "tells those confirmed for a job that is removed, and not those who only offered" do
      going(pat, morning, afternoon)
      going(dana, morning)
      cashier = job("Cashier", morning, needed: 2, confirmed: pat, volunteered: dana)
      job("Greeter", afternoon, confirmed: pat)

      expect(emails { edit(event_jobs_attributes: [{id: cashier.id, _destroy: "true"}]) }).to eq([["Pat",
        "[Troop 1234] You're no longer needed as Cashier (Morning) for Wreath Sale",
        "Hi, Pat, you're no longer needed as Cashier (Morning). Only that job has changed: you're still going to " \
        "Morning and Afternoon, and still on as Greeter (Afternoon). If that's a surprise, please ask an organizer."]])
    end

    it "says nothing about a new name for a job or a time slot" do
      going(pat, morning)
      cashier = job("Cashier", morning, confirmed: pat)

      expect(emails {
        edit(event_shifts_attributes: [{id: morning.id, name: "9–12"}], event_jobs_attributes: [{id: cashier.id, name: "Till", shift_key: morning.id.to_s}])
      }).to be_empty
      expect(plan(pat)).to eq("9–12 (Till)")
    end
  end
end
