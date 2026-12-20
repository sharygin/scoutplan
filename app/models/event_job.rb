# A job an event needs filled, such as "Driver" or "Cashier" (#4). `needed` counts confirmed
# people: anyone going can volunteer until that many are confirmed, and an organizer confirms
# volunteers or assigns someone going. `audience` limits who is offered it.
class EventJob < ApplicationRecord
  AUDIENCES = %w[anyone adults youth].freeze

  belongs_to :event, touch: true
  has_many :signups, class_name: "EventJobSignup", dependent: :destroy

  validates :name, presence: true
  validates :needed, numericality: {only_integer: true, greater_than: 0}
  validates :audience, inclusion: {in: AUDIENCES}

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

  # "2 drivers": the remaining count with the name in the plural. A name in ordinary title case
  # is lowered to read as part of a sentence; one with other capitals (an acronym) is left.
  def remaining_phrase(count = remaining)
    label = (name == name.capitalize) ? name.downcase : name
    "#{count} #{label.pluralize(count)}"
  end
end
