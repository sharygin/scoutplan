module EventShiftsHelper
  # For the box that asks about cancelling a time slot (#101): the time slots of each person going,
  # without saying who, or none when removing one changes nothing for them
  def shift_picks(event)
    return [] unless event.persisted? && event.published? && !event.started?

    event.event_rsvps.select(&:going?).map { |rsvp| rsvp.event_shift_ids.map(&:to_s) }
  end
end
