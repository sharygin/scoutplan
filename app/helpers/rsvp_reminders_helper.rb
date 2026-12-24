module RsvpRemindersHelper
  # When families who haven't answered hear from Scoutplan: the unit's weekly prompt, if it
  # is on, and the last call, which always goes out. Separate from the event's own reminder.
  def rsvp_reminders_hint(unit)
    settings = unit.settings(:communication)
    return t("events.partials.form.rsvp.reminders_last_call") unless RsvpNagJob.enabled?(unit)

    t("events.partials.form.rsvp.reminders_with_prompts",
      day: settings.rsvp_nag_day_of_week.to_s.capitalize,
      hour: Time.utc(2000, 1, 1, settings.rsvp_nag_hour_of_day.to_i).strftime("%-l %p"))
  end
end
