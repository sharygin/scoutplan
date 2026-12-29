# A job an event needs filled, such as "Driver" or "Cashier" (#4). `needed` counts confirmed
# people: anyone going can volunteer until that many are confirmed, and an organizer confirms
# volunteers or assigns someone going. `audience` limits who is offered it. A job is for one of the
# event's time slots, or for the whole event (#101).
class EventJob < ApplicationRecord
  AUDIENCES = %w[anyone adults youth].freeze

  belongs_to :event, touch: true
  belongs_to :event_shift, optional: true
  has_many :signups, class_name: "EventJobSignup", dependent: :destroy

  validates :name, presence: true
  validates :needed, numericality: {only_integer: true, greater_than: 0}
  validates :audience, inclusion: {in: AUDIENCES}
  validate :shift_is_of_this_event, if: :event_shift

  # The key of its time slot on the event form, blank for the whole event; nil when the form didn't
  # say, which leaves it as it is
  attr_accessor :shift_key

  default_scope { order(:position, :id) }

  def confirmed_signups
    signups.select(&:confirmed?)
  end

  def volunteered_signups
    signups.reject(&:confirmed?)
  end

  def confirmed_count
    confirmed_signups.size
  end

  def volunteered_count
    volunteered_signups.size
  end

  def remaining
    [needed - confirmed_count, 0].max
  end

  def filled?
    remaining.zero?
  end

  # Whether this member is someone the job is offered to; going is checked where they sign up.
  def open_to?(member)
    case audience
    when "adults" then member.adult?
    when "youth" then member.youth?
    else true
    end
  end

  def signup_for(member)
    member_id = member.respond_to?(:id) ? member.id : member
    signups.find { |signup| signup.unit_membership_id == member_id }
  end

  # "Cashier (Morning)", or "Driver" for the whole event
  def label
    with_details(name, event_shift&.name)
  end

  # Whether an answer puts someone at the event while this job is done
  def during?(rsvp)
    rsvp.going? && (event_shift_id.nil? || rsvp.event_shift_ids.include?(event_shift_id))
  end

  # Whether somebody can't well do both
  def overlaps?(other)
    [event_shift_id, other.event_shift_id].compact.uniq.size < 2
  end

  # "2 drivers" or "1 cashier (Morning)": the remaining count with the name in the plural. A name in
  # ordinary title case is lowered to read as part of a sentence; one with other capitals (an
  # acronym) is left.
  def remaining_phrase(count = remaining, note: nil)
    noun = (name == name.capitalize) ? name.downcase : name
    with_details("#{count} #{noun.pluralize(count)}", event_shift&.name, note)
  end

  private

  def with_details(text, *details)
    details.compact.any? ? "#{text} (#{details.compact.join(", ")})" : text
  end

  def shift_is_of_this_event
    errors.add(:event_shift, "must be one of the event's") unless event_shift.event == event
  end
end
