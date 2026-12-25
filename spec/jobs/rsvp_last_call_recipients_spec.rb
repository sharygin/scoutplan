# frozen_string_literal: true

require "rails_helper"

# Last calls also reach the parents of a youth who hasn't answered, and name who is missing
RSpec.describe RsvpLastCallJob, type: :job do
  let(:event) { FactoryBot.create(:event, :published, :requires_rsvp) }
  let(:unit) { event.unit }
  let(:parent) { FactoryBot.create(:member, unit: unit) }
  let(:youth) { FactoryBot.create(:member, :youth, unit: unit) }
  let(:sibling) { FactoryBot.create(:member, :youth, unit: unit) }

  before do
    [youth, sibling].each { |child| child.parent_relationships.create!(parent_unit_membership: parent) }
    parent.reload
    answer(parent)
  end

  def answer(member)
    event.rsvps.create!(unit_membership: member, respondent: parent, response: "accepted")
  end

  def recipients
    notifier = instance_double(RsvpLastCallNotifier, deliver_later: nil)
    allow(RsvpLastCallNotifier).to receive(:with).and_return(notifier)
    described_class.new.perform(event.id)
    sent = nil
    expect(notifier).to(have_received(:deliver_later) { |members| sent = members })
    sent
  end

  it "includes a parent once, however many of their children haven't answered" do
    expect(recipients.count(parent)).to eq(1)
    expect(recipients).to include(youth, sibling)
  end

  it "leaves the parent out once the whole family has answered" do
    [youth, sibling].each { |child| answer(child) }

    expect(recipients).not_to include(parent, youth, sibling)
  end

  it "sends nothing when the unit has switched last calls off" do
    unit.settings(:communication).update!(rsvp_last_call: "false")
    expect(RsvpLastCallNotifier).not_to receive(:with)

    described_class.new.perform(event.id)
  end

  it "names only the members who haven't answered" do
    answer(sibling)
    mail = RsvpLastCallMailer.with(recipient: parent, event: Event.find(event.id)).rsvp_last_call_notification

    [mail.html_part, mail.text_part].each do |part|
      expect(part.body.decoded).to include("We still need an answer for #{youth.first_name},")
    end
  end
end
