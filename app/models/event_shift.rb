class EventShift < ApplicationRecord
  belongs_to :event
  has_many :event_jobs, dependent: :destroy

  validates_presence_of :name

  # What the event form's jobs call it by: its id or, until it has one, what the form made up
  attr_writer :key

  def key
    @key.presence || id&.to_s
  end

  def accepted_rsvps
    rsvps = event.rsvps.accepted
    rsvps.select { |rsvp| rsvp.event_shift_ids.include?(id) }
  end

  def attendees
    accepted_rsvps.map(&:member)
  end
end
