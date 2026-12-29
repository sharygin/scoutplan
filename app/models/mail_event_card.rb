# What the event card in an email says to one member (mailer_components/_event_card), so that the
# HTML and plain-text versions agree (#75).
class MailEventCard
  attr_reader :event, :member

  # +tally+: whether to show the row of RSVP counts. Left out, organizers of the event and members
  # with "Show RSVP counts for all events in messages" on see it.
  # +released+: labels of jobs the email says the member is no longer needed for
  def initialize(event, member, tally: nil, released: [])
    @event = event
    @member = member
    @tally = tally
    @released = released
  end

  # Always in the unit's time zone, whichever zone the event was loaded in
  def starts_at
    event.starts_at.in_time_zone(event.unit.time_zone)
  end

  def ends_at
    event.ends_at.in_time_zone(event.unit.time_zone)
  end

  # "Jan 2–4, Sat–Mon" or "Jan 31–Feb 2, Sat–Mon"
  def dates
    dates, days = starts_at.strftime("%b %-d"), starts_at.strftime("%a")
    return "#{dates}, #{days}" if single_day?

    last = ends_at.strftime((starts_at.month == ends_at.month) ? "%-d" : "%b %-d")
    "#{dates}–#{last}, #{days}–#{ends_at.strftime("%a")}"
  end

  # "5 PM–11 AM" or "7–8:30 PM"; nil for an all-day event
  def times
    return if event.all_day?

    start, finish = [starts_at, ends_at].map { |time| time.strftime(time.min.zero? ? "%-l %p" : "%-l:%M %p") }
    return start if start == finish

    start = start.split.first if single_day? && start.split.last == finish.split.last
    "#{start}–#{finish}"
  end

  def location
    event.location.presence || event.address.presence
  end

  def closed?
    event.requires_rsvp? && !event.rsvp_open?
  end

  def family_rsvp
    @family_rsvp ||= FamilyRsvp.new(member, event)
  end

  # {member id => their time slots and jobs, or nil}, for the family's row; empty when nobody has any
  def plans
    return {} unless event.shifts? || event.jobs?

    plans = family_rsvp.shown_members.to_h { |person| [person.id, EventPlan.new(event, person.id).summary(released: (person.id == member.id) ? @released : [])] }
    plans.values.any? ? plans : {}
  end

  # :respond, :complete or :change, or nil when this member can't answer now
  def action
    return unless event.rsvp_open? && EventPolicy.new(member, event).rsvp?

    family_rsvp.action
  end

  def tally?
    return false unless event.requires_rsvp?
    return @tally unless @tally.nil?

    organizer? || member.settings(:communication).receives_all_rsvps.to_s == "true"
  end

  # Organizers see their row even on an event without RSVPs, where it only says who they are
  def organizer?
    @organizer ||= event.organizer?(member)
  end

  # "14 going · 3 declined · 9 pending · still needed: 2 drivers"
  def tally
    dashboard = EventDashboard.new(event)
    jobs = event.unfilled_jobs_summary
    [I18n.t("mail_event_card.going", count: dashboard.acceptance_count),
      I18n.t("mail_event_card.declined", count: dashboard.declines_count),
      I18n.t("mail_event_card.pending", count: dashboard.non_respondent_count),
      (I18n.t("mail_event_card.still_needed", jobs: jobs) if jobs)].compact.join(" · ")
  end

  # Only for those the dashboard would open for: a member may see the counts without being an organizer
  def dashboard_link?
    EventDashboardPolicy.new(member, EventDashboard.new(event)).index?
  end

  # Cost and payment, and whether the event still needs people, for events that have them
  def notes
    [cost, headcount].compact
  end

  private

  def single_day?
    starts_at.to_date == ends_at.to_date
  end

  def cost
    return unless event.requires_payment?

    cost = I18n.t("mail_event_card.cost", cost: EventPresenter.new(event, member).cost)
    return cost unless family_rsvp.any_accepted?

    status = (family_rsvp.payment_status == :in_full) ? "fully_paid" : "payment_outstanding"
    "#{cost} · #{I18n.t("events.partials.event_row.#{status}")}"
  end

  def headcount
    I18n.t("mail_event_card.headcount") if event.rsvp_open? && !event.headcount_met?
  end
end
