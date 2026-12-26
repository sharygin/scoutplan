# frozen_string_literal: true

require "rails_helper"

# A campout for Hawk Patrol: Riley is a Hawk, Dana is Riley's parent, Alex is Riley's sibling, and Kim
# has nothing to do with it (#61)
RSpec.describe Event::Invitees do
  let(:unit) { FactoryBot.create(:unit) }
  let(:dana) { FactoryBot.create(:member, unit: unit) }
  let(:riley) { child("Hawk Patrol") }
  let(:alex) { child }
  let(:kim) { FactoryBot.create(:member, unit: unit) }
  let(:tags) { ["hawk patrol"] }
  let(:campout) do
    FactoryBot.create(:event, :published, unit: unit, requires_rsvp: true, tag_list: tags,
      rsvp_closes_at: 7.days.from_now, starts_at: 10.days.from_now, ends_at: 11.days.from_now)
  end
  let(:event) { Event.find(campout.id) }

  def child(*tags)
    FactoryBot.create(:member, :youth, unit: unit, tag_list: tags).tap do |youth|
      MemberRelationship.create!(parent_unit_membership: dana, child_unit_membership: youth)
    end
  end

  def answer(member, response)
    FactoryBot.create(:event_rsvp, event: campout, unit_membership: member, respondent: member.youth? ? dana : member, response: response)
  end

  def family(member)
    FamilyRsvp.new(UnitMembership.find(member.id), event)
  end

  def pending_counts
    [event.non_respondents.size, EventDashboard.new(event).non_respondent_count, EventRsvpTally.new(unit, [event]).for(event).non_respondent_count]
  end

  before { [riley, alex, kim, campout] }

  context "without tags" do
    let(:tags) { [] }

    it "asks and tells everyone" do
      everyone = [dana, riley, alex, kim]
      expect(event.asked_members).to match_array(everyone)
      expect(event.told_members).to match_array(everyone)
      expect(event.non_respondents).to match_array(everyone)
      expect(pending_counts).to eq([4, 4, 4])
      expect(family(kim).action).to eq(:respond)
      expect(family(alex).unanswered_members.map(&:id)).to contain_exactly(dana.id, riley.id, alex.id)
    end
  end

  it "asks those with the tag and tells their parents" do
    expect(event.asked_members).to eq([riley])
    expect(event.told_members).to contain_exactly(riley, dana)
    expect([riley, dana, alex, kim].map { |member| event.tells?(member) }).to eq([true, true, false, false])
    expect(pending_counts).to eq([1, 1, 1])
    expect(event.non_invitees).to contain_exactly(dana, alex, kim)
  end

  it "leaves inactive people out" do
    riley.update!(status: "inactive")
    expect(event.asked_members).to be_empty
    expect(pending_counts).to eq([0, 0, 0])
  end

  it "is done with a family once those asked have answered" do
    expect(family(dana)).to have_attributes(action: :respond, incomplete?: true)
    expect(family(dana).shown_members.map(&:id)).to eq([riley.id])
    answer(dana, "accepted")
    expect(family(dana)).to have_attributes(action: :complete, incomplete?: true)
    answer(riley, "declined")
    expect(family(dana)).to have_attributes(action: :change, incomplete?: false)
    expect(RsvpService.new(dana, event).family_fully_responded?).to be true
    expect(pending_counts).to eq([0, 0, 0])
  end

  it "lets anyone else answer, and counts them" do
    expect(family(kim)).to have_attributes(action: :anyway, involved?: false, incomplete?: false)
    expect(EventPolicy.new(kim, event).rsvp?).to be true
    answer(kim, "accepted")
    expect(family(kim)).to have_attributes(action: :change, involved?: true)
    expect(event.notification_recipients).to include(kim)
    expect(EventRsvpTally.new(unit, [event]).for(event)).to have_attributes(acceptance_count: 1, non_respondent_count: 1)
  end

  it "keeps the event in the calendar feed of a family that isn't asked" do
    expect(RsvpService.new(kim, event).family_fully_declined?).to be false
    answer(kim, "declined")
    expect(RsvpService.new(kim, Event.find(campout.id)).family_fully_declined?).to be true
  end

  it "adds up the people with any of several tags, once each" do
    riley.update!(tag_list: ["Hawk Patrol", "Venturing"])
    kim.update!(tag_list: ["Venturing"])
    event.update!(tag_list: ["Hawk Patrol", "Venturing"])
    both = Event.find(campout.id)
    expect(both.asked_members).to contain_exactly(riley, kim)
    expect(EventRsvpTally.new(unit, [both]).for(both).non_respondent_count).to eq(2)
  end

  it "asks nobody when nobody has the tag, and everyone when its only tag is deleted" do
    event.update!(tag_list: ["Eagle Patrol"])
    expect(Event.find(campout.id).told_members).to be_empty
    unit.unit_tags.find_by(name: "Eagle Patrol").destroy!
    expect(Event.find(campout.id).asked_members.size).to eq(4)
  end

  it "keeps to the unit when another has a tag of the same name" do
    stranger = FactoryBot.create(:member, tag_list: ["Hawk Patrol"])
    theirs = FactoryBot.create(:event, unit: stranger.unit, requires_rsvp: true, tag_list: ["Hawk Patrol"])
    expect(event.asked_members).to eq([riley])
    expect(Event.find(theirs.id).asked_members).to eq([stranger])
    expect(pending_counts).to eq([1, 1, 1])
  end

  describe "messages" do
    before do
      unit.settings(:communication).update!(rsvp_nag: "true", rsvp_last_calls: "true")
      UnitMembership.find_each { |member| member.update_columns(contactable: true) }
    end

    it "nudges the scout and the parent, and nobody else" do
      nudged = [riley, dana, alex, kim].select { |member| RsvpNagJob.new.tap { |job| job.instance_variable_set(:@unit, unit) }.next_needing_rsvp(member) }
      expect(nudged).to contain_exactly(riley, dana)
    end

    it "sends the last call to the scout and the parent" do
      job = RsvpLastCallJob.new
      allow(job).to receive(:event).and_return(event)
      expect(job.send(:recipients)).to contain_exactly(riley, dana)
    end

    it "reminds only them when the event takes no RSVPs" do
      event.update!(requires_rsvp: false)
      expect(event.notification_recipients).to contain_exactly(riley, dana)
    end

    it "tells them, and anyone else going, when it's cancelled" do
      answer(kim, "accepted")
      cancellation = EventCancellation.new(event)
      cancellation.message_audience = "active_members"
      expect(cancellation.recipients).to contain_exactly(riley, dana, kim)
    end

    it "doesn't list it as waiting for an answer from others" do
      expect([dana, alex, kim].map { |member| RsvpService.new(member).unresponded_events.size }).to eq([1, 0, 0])
      helper = Class.new { include RsvpHelper }.new
      expect([dana, alex, kim].map { |member| helper.open_rsvps(member).size }).to eq([1, 0, 0])
    end

    it "asks by text only about those asked" do
      texter = EventPromptTexter.new(dana.user, event)
      expect(texter.instance_variable_get(:@family_presenter).active.map(&:id)).to eq([riley.id])
    end
  end
end
