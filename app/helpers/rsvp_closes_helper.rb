module RsvpClosesHelper
  # "Closes Dec 30 (6 days)", counting calendar days in the unit's time zone
  def rsvp_closes_label(event)
    zone = event.unit.time_zone
    closes = event.rsvp_closes_at.in_time_zone(zone).to_date
    days = (closes - Time.current.in_time_zone(zone).to_date).to_i
    return t("rsvp_closes.today", date: closes.strftime("%b %-d")) unless days.positive?

    t("rsvp_closes", count: days, date: closes.strftime("%b %-d"))
  end
end
