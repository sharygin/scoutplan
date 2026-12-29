# Puts people right after the event form changes an event's time slots and jobs, and tells them what it
# means for them (#101). Make one before saving the event, then apply it:
#
#   update = EventPlanUpdate.new(event, by: current_member)
#   event.update!(...)
#   update.apply!
#
# When a time slot is cancelled and others are left, those who also picked another keep that. Those
# who picked only the cancelled one go back to Pending, since nobody has said they'd come to the
# rest. Without any time slots left there is nothing to pick, and everyone going still is.
class EventPlanUpdate
  # by: the organizer, who needn't be told. notify and note are for a cancelled time slot.
  def initialize(event, by:, notify: true, note: nil)
    @event = event
    @by = by
    @notify = notify
    @note = note.presence
    @shifts = event.event_shifts.reload.to_a
    @jobs = jobs
    @picks = event.event_rsvps.reload.select(&:going?).to_h { |rsvp| [rsvp.unit_membership_id, rsvp.event_shift_ids] }
  end

  def apply!
    @event.reload
    @cancelled = @shifts - @event.event_shifts
    ActiveRecord::Base.transaction do
      divide_jobs
      combine_jobs
      leave_cancelled_shifts if @cancelled.any?
    end
    tell if @event.published? && !@event.started?
  end

  private

  def jobs
    @event.event_jobs.reload.includes(:event_shift, :signups).to_a
  end

  # A job for the whole event that is now one for each time slot: its people are on it in those they
  # are going to
  def divide_jobs
    now = jobs
    @jobs.reject(&:event_shift_id).each do |before|
      first = now.find { |job| job == before && job.event_shift_id }
      next unless first

      others = (now - @jobs).select { |job| job.event_shift_id && alike?(job, first) }
      others.each { |job| add_people(job, before.signups) }
      first.signups.reject { |signup| there_for?(signup, first) }.each(&:destroy!)
    end
  end

  # The other way about: people on any of them are on the one for the whole event
  def combine_jobs
    now = jobs
    now.reject(&:event_shift_id).each do |job|
      before = @jobs.find { |other| other == job && other.event_shift_id }
      next unless before

      gone = (@jobs - now).select { |other| other.event_shift_id && alike?(other, before) }
      gone.each { |other| add_people(job, other.signups) }
    end
  end

  def alike?(job, other)
    [job.name, job.needed, job.audience] == [other.name, other.needed, other.audience]
  end

  def add_people(job, signups)
    signups.select { |signup| there_for?(signup, job) }.each do |signup|
      place = job.signups.find_or_initialize_by(unit_membership_id: signup.unit_membership_id)
      place.assign_attributes(confirmed_at: signup.confirmed_at, confirmed_by_id: signup.confirmed_by_id) unless place.confirmed?
      place.save!(validate: false)
    end
  end

  # Someone who has yet to pick time slots could be there for any
  def there_for?(signup, job)
    picks = @picks.fetch(signup.unit_membership_id, [])
    job.event_shift_id.nil? || picks.empty? || picks.include?(job.event_shift_id)
  end

  def cancelled_ids
    @cancelled.map(&:id)
  end

  # Straight to the column: nobody has changed their answer, so there is nothing to confirm or
  # approve. After the event has started, this is a record of who came, and they still did.
  def leave_cancelled_shifts
    any_left = @event.event_shifts.any?
    @event.event_rsvps.reject { |rsvp| (rsvp.event_shift_ids & cancelled_ids).empty? }.each do |rsvp|
      left = rsvp.event_shift_ids - cancelled_ids
      if left.empty? && any_left && rsvp.going? && !@event.started?
        rsvp.destroy!
      else
        rsvp.update_columns(event_shift_ids: left)
      end
    end
    @event.update_columns(rsvps_updated_at: Time.current)
  end

  def tell
    lost = lost_jobs
    in_cancelled = @event.event_shifts.any? ? @picks.select { |_, ids| (ids & cancelled_ids).any? }.keys : []
    tell_of_cancelled_shifts(in_cancelled, lost) if @notify

    lost.each do |member_id, jobs|
      if in_cancelled.include?(member_id)
        next if @notify

        jobs = jobs.reject { |job| cancelled_ids.include?(job.event_shift_id) }
      end
      member = member(member_id)
      next if jobs.empty? || !EventJobNotice.for?(member, by: @by)

      EventJobNotice.deliver(@event, member, by: @by, released: jobs.map { |job| EventJobNotice.released(job) })
    end
  end

  # {member id => jobs they were confirmed for and aren't now}. A job renamed, moved to a time slot or
  # out of one is still theirs.
  def lost_jobs
    kept = jobs.flat_map { |job| job.confirmed_signups.map { |signup| [signup.unit_membership_id, job] } }.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    @jobs.each_with_object({}) do |job, lost|
      job.confirmed_signups.each do |signup|
        id = signup.unit_membership_id
        (lost[id] ||= []) << job unless kept.fetch(id, []).any? { |other| still?(job, other) }
      end
    end
  end

  def still?(job, other)
    job == other || job.label == other.label ||
      (job.name == other.name && (job.event_shift_id.nil? || other.event_shift_id.nil?))
  end

  # Each person and, for youth, their parents: one message each, about everyone in the family
  def tell_of_cancelled_shifts(member_ids, lost)
    about = Hash.new { |hash, key| hash[key] = [] }
    member_ids.each do |id|
      member = member(id)
      details = {id: id, jobs: lost.fetch(id, []).map { |job| EventJobNotice.released(job) },
                 shifts: (@picks[id] & cancelled_ids).map { |shift_id| @cancelled.find { |shift| shift.id == shift_id }.name }}
      [member, *(member.youth? ? member.parents : [])].uniq.each { |recipient| about[recipient] << details }
    end

    about.each do |recipient, people|
      next if recipient.user == @by&.user || !recipient.contactable_via?(:any)

      EventShiftCancellationNotifier.with(event: @event, shifts: @cancelled.map(&:name), people: people, note: @note, by: @by)
        .deliver_later(recipient)
    end
  end

  def member(id)
    @event.unit.unit_memberships.find(id)
  end
end
