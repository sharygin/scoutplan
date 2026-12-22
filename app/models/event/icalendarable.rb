# frozen_string_literal: true

require "icalendar"

module Event::Icalendarable
  extend ActiveSupport::Concern

  FILE_EXTENSION_ICAL = ".ics"

  # Unit Settings → Calendar → Reminder; "none" isn't here, so it adds no alarm
  ICAL_REMINDERS = { "1h" => "-PT1H", "1d" => "-P1D" }.freeze

  def to_ical
    cal = Icalendar::Calendar.new
    cal.append_custom_property("METHOD", "PUBLISH")
    cal.add_event(to_ical_event)
    cal.to_ical
  end

  def to_ical_event
    ical_event = Icalendar::Event.new
    ical_event.uid           = ical_uid
    ical_event.dtstamp       = ical_datetime(ical_updated_at)
    ical_event.last_modified = ical_datetime(ical_updated_at)
    ical_event.summary     = ical_title
    ical_event.dtstart     = ical_starts_at
    ical_event.dtend       = ical_ends_at
    ical_event.location    = online ? website : full_address
    ical_event.description = description&.to_plain_text || short_description
    ical_event.url         = Rails.application.routes.url_helpers.unit_event_url(unit, id, host: ENV.fetch("APP_HOST"))
    ical_event.status      = "CANCELLED" if cancelled?

    ical_event.append_custom_property("ORGANIZER", "CN=#{unit.name}")

    add_alarms(ical_event)

    ical_event
  end

  # The same on every refresh, so calendar apps update the event they have instead of
  # replacing it with a new one
  def ical_uid
    "event-#{id}@#{ENV.fetch("APP_HOST")}"
  end

  # when anything shown in the calendar last changed; renaming a location doesn't touch its events
  def ical_updated_at
    [self, unit, unit.settings(:calendar), description, *event_locations, *event_locations.map(&:location)].filter_map { |r| r&.updated_at }.max
  end

  def ical_filename
    "#{unit.name} #{title} on #{starts_at.strftime('%b %-d %Y')}#{FILE_EXTENSION_ICAL}"
  end

  def ical_title
    res = [unit.calendar_prefix, title].compact.join(" - ")
    res += " (DRAFT)" if draft?
    res += " (CANCELLED)" if cancelled?
    res
  end

  def add_alarms(ical_event)
    trigger = ICAL_REMINDERS[unit.settings(:calendar).reminder]
    return unless trigger

    ical_event.alarm do |a|
      a.action = "DISPLAY"
      a.summary = ical_event.summary
      a.trigger = trigger
    end
  end

  def ical_starts_at
    return ical_date(starts_at.in_time_zone(unit.time_zone).beginning_of_day) if all_day?

    ical_datetime(starts_at)
  end

  def ical_ends_at
    return ical_date(ends_at.in_time_zone(unit.time_zone).end_of_day) if all_day?

    ical_datetime(ends_at)
  end

  def ical_date(val)
    Icalendar::Values::Date.new(val.utc, tzid: "UTC")
  end

  def ical_datetime(val)
    Icalendar::Values::DateOrDateTime.new(val.utc, tzid: "UTC")
  end
end
