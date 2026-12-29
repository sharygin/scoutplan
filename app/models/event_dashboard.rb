class EventDashboard
  attr_reader :event, :changes

  ORDER_CLAUSE = "users.last_name, users.first_name".freeze

  # changes: an EventDashboard::Changes already applied, when some aren't saved yet
  def initialize(event, changes: nil)
    @event = event
    @changes = changes
  end

  def acceptances
    @acceptances ||= @event.event_rsvps.includes(unit_membership: [:user, :parents, :children]).accepted_intent.order(ORDER_CLAUSE)
  end

  def declines
    @declines ||= @event.event_rsvps.includes(unit_membership: [:user, :parents, :children]).declined_intent.order(ORDER_CLAUSE)
  end

  def accepted_adult_count
    @accepted_adult_count ||= acceptances.adult.count
  end

  def accepted_youth_count
    @accepted_youth_count ||= acceptances.youth.count
  end

  def acceptance_count
    @acceptance_count ||= acceptances.count
  end

  def declines_count
    @declines_count ||= declines.count
  end

  def non_respondent_count
    @non_respondent_count ||= pending_members.size
  end

  def response_count
    @response_count ||= accepted_adult_count + accepted_youth_count + declines_count
  end

  def membership_count
    @membership_count ||= accepted_adult_count + accepted_youth_count + declines_count + non_respondent_count
  end

  def response_rate
    @response_rate ||= decline_rate + accept_rate
  end

  def non_response_rate
    @non_response_rate ||= 1 - response_rate
  end

  def decline_rate
    @decline_rate ||= declines_count / active_count.to_f
  end

  def accept_rate
    @accept_rate ||= acceptance_count / active_count.to_f
  end

  def non_invitee_count
    @non_invitee_count ||= not_asked_members.size
  end

  # Asked, and yet to answer
  def pending_members
    @pending_members ||= unanswered.last
  end

  # Those the app doesn't ask (#40): first the ones it should but can't reach, whom somebody has to
  # ask in person, then family and friends and anyone outside the event's groups, then anyone leaving
  def not_asked_members
    @not_asked_members ||= unanswered.first + @event.non_invitees.to_a + leaving_members
  end

  def reachability
    @reachability ||= Unit::Reachability.new(@event.unit)
  end

  # What is wrong with who is going, by what it is about (:youth, :adults, :total), as
  # [label key, number needed or allowed]. Two active adults is the Safeguarding Youth minimum for
  # any event; a higher minimum on the event takes its place.
  def warnings
    @warnings ||= {youth: youth_warning, adults: adults_warning, total: total_warning}.compact
  end

  # Places on jobs that a confirmed person has taken, and how many there are
  def job_places
    jobs = event.event_jobs.includes(:signups).to_a
    [jobs.sum { |job| [job.confirmed_count, job.needed].min }, jobs.sum(&:needed)]
  end

  # Under a time slot, without those for another one
  def job_signups_for(member, shift: nil)
    @job_signups ||= EventJobSignup.joins(:event_job).includes(event_job: :event_shift).where(event_jobs: {event_id: event.id})
      .order("event_jobs.id").group_by(&:unit_membership_id)
    signups = @job_signups.fetch(member.id, [])
    shift ? signups.select { |signup| [nil, shift.id].include?(signup.event_job.event_shift_id) } : signups
  end

  # [time slot, its jobs] pairs, starting with those for the whole event, under nil
  def job_groups
    jobs = event.event_jobs.includes(:event_shift, signups: {unit_membership: :user}).group_by(&:event_shift_id)
    [nil, *event.event_shifts].filter_map { |shift| [shift, jobs[shift&.id]] if jobs.key?(shift&.id) }
  end

  def moved?(member)
    changes&.moved?(member)
  end

  def job_changed?(job, member)
    changes&.job_changed?(job, member)
  end

  def shift_groups
    going = acceptances.to_a
    groups = event.event_shifts.map { |shift| [shift, going.select { |rsvp| rsvp.event_shift_ids.include?(shift.id) }] }
    unassigned = going - groups.flat_map(&:last)
    groups << [nil, unassigned] if unassigned.any?
    groups
  end

  def active_count
    @active_count ||= accepted_adult_count + accepted_youth_count + declines_count + non_respondent_count
  end

  private

  SAFE_ADULTS = 2

  # An inactive member is on the dashboard only for their RSVP. While taking it away isn't saved yet,
  # they stay, to be seen and put back.
  def leaving_members
    return [] unless changes

    @event.unit.unit_memberships.status_inactive.where(id: changes.cleared_ids).includes(:user).order(ORDER_CLAUSE).references(:user).to_a
  end

  # [those who can't be reached, those who can]
  def unanswered
    @unanswered ||= @event.non_respondents.partition { |member| reachability.unreachable?(member) }
  end

  def youth_warning
    [:minimum, event.min_headcount_youth] if event.requires_youth_headcount? && accepted_youth_count < event.min_headcount_youth
  end

  def adults_warning
    if event.requires_adult_headcount? && accepted_adult_count < event.min_headcount_adult && event.min_headcount_adult >= SAFE_ADULTS
      return [:minimum, event.min_headcount_adult]
    end

    active = acceptances.count { |rsvp| rsvp.unit_membership.adult? && rsvp.unit_membership.status_active? }
    [:safe_adults, SAFE_ADULTS] if active < SAFE_ADULTS
  end

  def total_warning
    [:maximum, event.max_total_attendees] if event.limits_headcount? && acceptance_count > event.max_total_attendees
  end
end
