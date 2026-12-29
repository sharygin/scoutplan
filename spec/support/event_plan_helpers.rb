# frozen_string_literal: true

# A wreath sale in two time slots, with people going to one, both, or helping out (#101)
module EventPlanHelpers
  def self.included(base)
    base.before { Flipper.enable :deliver_email }
    base.let(:unit) { FactoryBot.create(:unit, name: "Troop 1234", allow_youth_rsvps: true) }
    base.let(:jo) { person("Jo", :admin) }
    base.let(:dana) { person("Dana") }
    base.let(:sam) { person("Sam", member_type: "youth", allow_youth_rsvps: true).tap { |sam| dana.child_relationships.create!(child_unit_membership: sam) } }
    base.let(:pat) { person("Pat") }
    base.let(:event) do
      FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, title: "Wreath Sale", allow_youth_rsvps: true,
        starts_at: 9.days.from_now, ends_at: 9.days.from_now + 8.hours, rsvp_closes_at: 8.days.from_now)
    end
    base.let(:morning) { event.event_shifts.find_or_create_by!(name: "Morning") }
    base.let(:afternoon) { morning && event.event_shifts.find_or_create_by!(name: "Afternoon") }
  end

  def person(first_name, *traits, **attributes)
    FactoryBot.create(:member, *traits, unit: unit, **attributes).tap do |member|
      member.user.update!(first_name: first_name, last_name: "Smith", nickname: nil)
    end
  end

  def going(member, *shifts, by: nil)
    event.rsvps.create!(unit_membership: member, respondent: by || (member.youth? ? dana : member), response: "accepted", event_shift_ids: shifts.map(&:id))
  end

  def job(name, shift = nil, needed: 1, confirmed: [], volunteered: [])
    event.event_jobs.create!(name: name, event_shift: shift, needed: needed).tap do |job|
      Array(confirmed).each { |member| job.signups.create!(unit_membership: member, confirmed_at: Time.current, confirmed_by: jo) }
      Array(volunteered).each { |member| job.signups.create!(unit_membership: member) }
    end
  end

  def plan(member)
    EventPlan.new(Event.find(event.id), member.id).summary
  end

  # Runs what is waiting to be sent, and returns the emails as [first name, subject, what it says above the card]
  def emails
    ActionMailer::Base.deliveries.clear
    perform_enqueued_jobs(except: ->(sending) { sending.class.name.include?("Twilio") }) { yield }
    ActionMailer::Base.deliveries.map do |mail|
      [User.find_by(email: mail.to).first_name, mail.subject, mail.text_part.body.decoded.split("\n\n#{event.title}\n").first.strip]
    end
  end
end
