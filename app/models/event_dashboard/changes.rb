# What an organizer has moved about on the event dashboard and not saved yet (#29): people's
# answers, and who is on which job. The page keeps the list and sends it with every step. The
# controller applies it in a transaction it rolls back, to draw the dashboard as it would be, or in
# one it keeps, to save it.
#
# Changes that turn out to change nothing, or aren't allowed, are dropped as they are applied.
class EventDashboard::Changes
  RESPONSES = %w[accepted declined none].freeze
  JOB_STATES = %w[confirmed volunteered].freeze

  # rsvps: {member id => response}; jobs: {[job id, member id] => state}
  attr_reader :rsvps, :jobs

  def initialize(event, by:, rsvps: nil, jobs: nil)
    @event = event
    @by = by
    @rsvps = (rsvps || {}).to_h.transform_keys(&:to_i).select { |_, response| RESPONSES.include?(response) }
    @jobs = (jobs || {}).to_h.flat_map { |job_id, states|
      states.map { |member_id, state| [[job_id.to_i, member_id.to_i], state] }
    }.to_h.select { |_, state| JOB_STATES.include?(state) }
    @moved_ids = []
    @asked = []
    @told = []
  end

  # Move someone to another list. Only someone going can be on a job.
  def move(member_id, response)
    return unless RESPONSES.include?(response)

    rsvps[member_id] = response
    drop_jobs(member_id) unless response == "accepted"
  end

  # Confirm, assign or un-confirm someone for a job. Assigning someone just moved back to
  # Pending means they are going after all.
  def put_on_job(job_id, member_id, state)
    return unless JOB_STATES.include?(state)

    jobs[[job_id, member_id]] = state
    rsvps[member_id] = "accepted" if state == "confirmed" && rsvps[member_id] == "none"
  end

  # Back to what is saved
  def undo(member_id)
    rsvps.delete(member_id)
    drop_jobs(member_id)
  end

  def apply(notify: true)
    before = answers
    confirmed_before = confirmed_jobs
    rsvps.select! { |member_id, response| apply_response(member_id, response, notify) }
    jobs.select! { |(job_id, member_id), state| apply_job(job_id, member_id, state, notify) }
    after = answers
    @moved_ids = (before.keys | after.keys).reject { |id| before[id] == after[id] }
    tell_of_jobs(confirmed_before, confirmed_jobs, notify)
  end

  def count
    rsvps.size + jobs.size
  end

  def any?
    count.positive?
  end

  def moved?(member)
    @moved_ids.include?(member.id)
  end

  # Those whose answer is taken away
  def cleared_ids
    rsvps.select { |_, response| response == "none" }.keys
  end

  def job_changed?(job, member)
    jobs.key?([job.id, member.id])
  end

  # Who gets a message the organizer can choose not to send
  def told
    @told.uniq
  end

  # Parents who are asked to approve, whatever the organizer chooses
  def asked
    @asked.uniq
  end

  private

  attr_reader :event, :by

  def drop_jobs(member_id)
    jobs.delete_if { |(_, id), _| id == member_id }
  end

  def answers
    event.rsvps.reload.to_h { |rsvp| [rsvp.unit_membership_id, rsvp.going? ? "accepted" : "declined"] }
  end

  # [job id, member id] of everyone confirmed for a job
  def confirmed_jobs
    EventJobSignup.confirmed.joins(:event_job).where(event_jobs: {event_id: event.id}).pluck(:event_job_id, :unit_membership_id)
  end

  # Tell those now confirmed for a job, and those who no longer are, whether they were un-confirmed or
  # moved out of Going: one email each, once the changes are kept. After the event has started, this
  # is a record of who came, and nobody needs to hear that they were taken off.
  def tell_of_jobs(before, after, notify)
    gained, lost = (after - before).group_by(&:last), (before - after).group_by(&:last)
    lost = {} if event.started?
    jobs = event.event_jobs.includes(:event_shift).index_by(&:id)

    (gained.keys | lost.keys).each do |member_id|
      member = member(member_id)
      next unless EventJobNotice.for?(member, by: by)

      @told << member
      next unless notify

      confirmed, released = [gained, lost].map { |pairs| pairs.fetch(member_id, []).map { |job_id, _| jobs.fetch(job_id) }.sort_by(&:position) }
      EventJobNotice.deliver(event, member, by: by, confirmed: confirmed, released: released.map { |job| EventJobNotice.released(job) })
    end
  end

  def member(id)
    event.unit.unit_memberships.find(id)
  end

  def apply_response(member_id, response, notify)
    rsvp = event.rsvps.find_or_initialize_by(unit_membership: member(member_id))
    if response == "none"
      return false if rsvp.new_record?

      rsvp.destroy!
      return true
    end
    return false if rsvp.persisted? && rsvp.going? == (response == "accepted")

    save_answer(rsvp, response, notify)
  end

  # Whoever moves the name is the respondent, so an organizer correcting a youth's own RSVP
  # settles it rather than sending it back for approval
  def save_answer(rsvp, response, notify)
    rsvp.confirmation_declined = !notify
    rsvp.update!(response: response, respondent: by)
    recipients = rsvp.confirmation_recipients.select { |recipient| recipient.contactable_via?(:any) }
    (rsvp.requires_approval? ? @asked : @told).concat(recipients)
    true
  end

  def apply_job(job_id, member_id, state, notify)
    job = event.event_jobs.find(job_id)
    member = member(member_id)
    signup = job.signups.find_or_initialize_by(unit_membership: member)

    if state == "volunteered"
      return false unless signup.confirmed?

      signup.unconfirm!
      return true
    end
    return false if signup.confirmed? || !job.open_to?(member) || !there_or_marked_going?(job, member, notify)

    signup.confirm!(by)
    true
  end

  # Someone who hasn't answered is marked going. Someone who said Regrets has to be moved first, and
  # going to an event with time slots means picking some, so there an answer has to come first too.
  def there_or_marked_going?(job, member, notify)
    rsvp = event.rsvps.find_by(unit_membership: member)
    return job.during?(rsvp) if rsvp
    return false if event.shifts? || !member.status_active?

    save_answer(event.rsvps.new(unit_membership: member), "accepted", notify)
  end
end
