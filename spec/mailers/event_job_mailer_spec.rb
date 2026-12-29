# frozen_string_literal: true

require "rails_helper"
require "support/event_plan_helpers"

describe EventJobMailer do
  include EventPlanHelpers

  def confirmation(names, released: [], by: jo)
    described_class.with(event: event, recipient: pat, job_names: names, released: released, confirmed_by: by).confirmation_email
  end

  def release(*jobs, to: pat)
    described_class.with(event: event, recipient: to, released: jobs.map { |job| EventJobNotice.released(job) }).release_email
  end

  # What it says above the event, in both versions
  def text(mail)
    plain, html = mail.text_part.body.decoded, mail.html_part.body.decoded
    first = plain.split("\n\n").first
    expect(Nokogiri::HTML(html).at_css("p").text.squish).to eq(first)
    first
  end

  it "confirms a job, and by whom" do
    going(pat)
    job("Driver", confirmed: pat)
    mail = confirmation(["Driver"])

    expect(mail.to).to eq([pat.email])
    expect(mail.subject).to eq("[Troop 1234] You're on as Driver for Wreath Sale")
    expect(text(mail)).to eq("Hi, Pat, Jo S. has confirmed you as Driver for this event. If you can no longer do it, please tell an organizer.")
    expect(mail.html_part.body.decoded).to include("<b>Driver</b>")
    expect(mail.text_part.body.decoded).to include("✓ Pat: Driver")
  end

  it "confirms several jobs in time slots at once" do
    going(pat, morning, afternoon)
    job("Cashier", morning, confirmed: pat)
    job("Greeter", afternoon, confirmed: pat)
    mail = confirmation(["Cashier (Morning)", "Greeter (Afternoon)"], by: nil)

    expect(mail.subject).to eq("[Troop 1234] You're on as Cashier (Morning) and Greeter (Afternoon) for Wreath Sale")
    expect(text(mail)).to eq("Hi, Pat, you're confirmed as Cashier (Morning) and Greeter (Afternoon) for this event. If you can no longer do them, please tell an organizer.")
    expect(mail.text_part.body.decoded).to include("✓ Pat: Morning (Cashier), Afternoon (Greeter)")
  end

  it "says someone still going is off a job, and what stays the same" do
    going(pat)
    expect(text(release(job("Driver")))).to eq("Hi, Pat, you're no longer needed as Driver. Only that job has changed: you're still going to the event. If that's a surprise, please ask an organizer.")

    expect(text(release(job("Cook"), job("Setup")))).to include("Only those jobs have changed")
  end

  it "says someone has moved from one job to another" do
    going(pat, morning, afternoon)
    job("Greeter", afternoon, confirmed: pat)
    mail = confirmation(["Greeter (Afternoon)"], released: [EventJobNotice.released(job("Cashier", morning))])

    expect(mail.subject).to eq("[Troop 1234] Your job for Wreath Sale has changed")
    expect(text(mail)).to eq("Hi, Pat, you're now on as Greeter (Afternoon), and no longer needed as Cashier (Morning). You're still going to Morning and Afternoon. If that's a surprise, please ask an organizer.")
  end

  it "says why when an organizer took them out of the time slot, marked them not going, or cleared their RSVP" do
    cashier = job("Cashier", morning)
    rsvp = going(pat, afternoon)
    expect(text(release(cashier))).to eq("Hi, Pat, an organizer has taken you off Morning, so you're no longer on as Cashier (Morning). You're still going to Afternoon. If that's a surprise, please ask an organizer.")

    rsvp.update!(response: "declined")
    mail = release(cashier)
    expect(mail.subject).to eq("[Troop 1234] You're no longer going to Wreath Sale")
    expect(text(mail)).to eq("Hi, Pat, an organizer has marked you as not going to this event, so you're no longer on as Cashier (Morning). If that's a surprise, please ask an organizer.")
    expect(mail.html_part.body.decoded).to include("Change</a>")

    rsvp.destroy!
    expect(release(cashier).subject).to eq("[Troop 1234] Your RSVP for Wreath Sale was cleared")
  end

  it "gives organizers the same row of counts as other emails with event cards, and nobody else" do
    organizer = person("Olly")
    event.event_organizers.create!(unit_membership: organizer, assigned_by: organizer)
    driver = job("Driver", needed: 2)
    [organizer, pat].each { |member| going(member) }

    mail = release(driver, to: organizer)
    expect(mail.html_part.body.to_s).to include("still needed: 2 drivers", "Dashboard")
    expect(mail.text_part.body.to_s).to match(/Organizer: 2 going · 0 declined · \d+ pending · still needed: 2 drivers/)

    mail = release(driver)
    expect(mail.html_part.body.to_s + mail.text_part.body.to_s).not_to match(/still needed|Dashboard/)
  end

  it "escapes names" do
    going(pat)
    expect(release(job("<i>Cook</i> & clean")).html_part.body.decoded).to include("<b>&lt;i&gt;Cook&lt;/i&gt; &amp; clean</b>")
  end
end
