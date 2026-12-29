# What one member is down for at an event (#101): the time slots they picked and the jobs they are on.
# Emails list it for each person in a family, to show what still stands after a change.
class EventPlan
  attr_reader :event, :member_id

  def initialize(event, member_id)
    @event = event
    @member_id = member_id
  end

  def rsvp
    return @rsvp if defined?(@rsvp)

    @rsvp = event.event_rsvps.find_by(unit_membership_id: member_id)
  end

  def going?
    rsvp.present? && rsvp.going?
  end

  def shifts
    @shifts ||= going? ? event.event_shifts.select { |shift| rsvp.event_shift_ids.include?(shift.id) } : []
  end

  # [job, signup] pairs, in the event's order
  def jobs
    @jobs ||= event.event_jobs.includes(:signups, :event_shift).filter_map { |job| [job, job.signup_for(member_id)] if job.signup_for(member_id) }
  end

  def confirmed_jobs
    jobs.filter_map { |job, signup| job if signup.confirmed? }
  end

  # "Morning (Cashier), Afternoon (Greeter, volunteered) · Driver", with jobs for the whole event last;
  # nil when there is nothing to add to going or not. Someone un-confirmed is still a volunteer, which an
  # email saying they're no longer needed for a job shouldn't list: released has the labels of those.
  def summary(released: [])
    return unless going?

    listed = jobs.reject { |job, signup| !signup.confirmed? && released.include?(job.label) }.group_by { |job, _| job.event_shift_id }
    parts = shifts.map { |shift| [shift.name, ("(#{names(listed[shift.id])})" if listed[shift.id])].compact.join(" ") }
    [parts.join(", ").presence, (names(listed[nil]) if listed[nil])].compact.join(" · ").presence
  end

  # Where they are going: "Morning and Afternoon", or "the event"
  def destination
    shifts.any? ? shifts.map(&:name).to_sentence : I18n.t("event_plan.the_event")
  end

  private

  def names(jobs)
    jobs.map { |job, signup| signup.confirmed? ? job.name : I18n.t("event_plan.volunteered", job: job.name) }.join("; ")
  end
end
