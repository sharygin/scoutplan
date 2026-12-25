module RsvpRemindersHelper
  # When families who haven't answered hear from Scoutplan: the unit's weekly prompt and the last
  # call, each if it is on. Separate from the event's own reminder.
  def rsvp_reminders_hint(unit)
    settings = unit.settings(:communication)
    last_call = unit.rsvp_last_calls?
    return t("events.partials.form.rsvp.#{last_call ? "reminders_last_call" : "reminders_none"}") unless RsvpNagJob.enabled?(unit)

    t("events.partials.form.rsvp.#{last_call ? "reminders_with_prompts" : "reminders_prompts_only"}",
      day: settings.rsvp_nag_day_of_week.to_s.capitalize,
      hour: Time.utc(2000, 1, 1, settings.rsvp_nag_hour_of_day.to_i).strftime("%-l %p"))
  end
end
