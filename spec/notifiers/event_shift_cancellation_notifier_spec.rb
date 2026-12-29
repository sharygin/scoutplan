# frozen_string_literal: true

require "rails_helper"
require "support/event_plan_helpers"

# The text message; the emails are in event_plan_update_spec
describe EventShiftCancellationNotifier do
  include EventPlanHelpers

  def text_for(recipient, *people, note: nil)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("TWILIO_NUMBER").and_return("+15555550100")
    people = people.map { |person, jobs| {id: person.id, shifts: ["Morning"], jobs: jobs} }
    described_class.with(event: event, shifts: ["Morning"], people: people, note: note, by: jo).deliver(recipient)
    sent = Noticed::Notification.last
    sent.event.format_for_twilio(sent)["Body"].strip
  end

  before { afternoon }

  it "says what is cancelled and what it leaves someone with" do
    going(pat, afternoon)
    expect(text_for(pat, [pat, []])).to match(%r{\AHi, Pat\. Wreath Sale: Morning is cancelled, the rest is still on\. You're still going to Afternoon\. There's nothing you need to do\. http\S+\z})
  end

  it "speaks for a family, with the note as it was written" do
    going(dana, afternoon)
    expect(text_for(dana, [dana, []], [sam, []], note: "It's cold & wet")).to include("Dana is still going to Afternoon. Sam had picked only Morning. " \
      "Please answer again for Sam. “It's cold & wet” – Jo S. http")
  end
end
