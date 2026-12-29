# Carries what an edit changed on one event of a series over to others in it, usually the later ones
# (#79). Take a snapshot before saving the event, then apply:
#
#   update = EventSeriesUpdate.new(event, other_events)
#   event.update!(...)
#   update.apply!
#
# Only the details the edit changed are touched, and another event that already had its own version
# of one (moved to another day, say, or given another title) keeps it. RSVPs stay as they are.
# Attached files aren't carried over.
class EventSeriesUpdate
  ATTRIBUTES = %w[title event_category_id short_description requires_rsvp includes_activity activity_name all_day status
    max_total_attendees min_headcount_adult min_headcount_youth shift_name send_reminder medical_forms_required
    cost_youth cost_adult online website online_url packing_list_ids allow_youth_rsvps].freeze

  # The events that were updated, and those that kept something of their own
  attr_reader :updated, :kept

  # plan: what to pass to EventPlanUpdate for the people going to the other events
  def initialize(event, other_events, plan: {by: nil})
    @event = event
    @other_events = other_events.to_a
    @plan = plan
    @before = snapshot(event)
    @updated = []
    @kept = []
  end

  def apply!
    @event.reload
    @after = snapshot(@event)
    @other_events.each { |other| carry_over(other) } if @before != @after
  end

  private

  def snapshot(event)
    {details: details(event), photo: event.cover_photo.blob&.checksum, schedule: schedule(event), locations: locations(event),
     organizers: event.event_organizers.reload.map(&:unit_membership_id),
     shifts: event.event_shifts.reload.to_h { |shift| [shift.id, shift.slice(:name)] },
     jobs: event.event_jobs.reload.to_h { |job| [job.id, job.slice(:name, :needed, :audience, :event_shift_id)] }}
  end

  def details(event)
    event.attributes.slice(*ATTRIBUTES).transform_values { |value| value.is_a?(String) ? value.presence : value }
      .merge("description" => event.description.body&.to_html.presence, "tag_list" => event.tag_list.sort)
  end

  # Dates and times as they relate to the event's first day, so that events in different weeks can
  # be compared, and moved by the same amount
  def schedule(event)
    first = local(event, event.starts_at)
    {day: first.to_date.cwday, time: first.seconds_since_midnight,
     ends: offset(event, event.ends_at), closes: offset(event, event.read_attribute(:rsvp_closes_at)),
     opens: offset(event, event.rsvp_opens_at), date: first.to_date}
  end

  def offset(event, time)
    return unless time

    time = local(event, time)
    [(time.to_date - local(event, event.starts_at).to_date).to_i, time.seconds_since_midnight]
  end

  def local(event, time)
    time.in_time_zone(event.unit.time_zone)
  end

  def locations(event)
    event.event_locations.reload.to_h { |location| [location.location_type, location.slice(:location_id, :url)] }
  end

  def carry_over(other)
    @own_details = false
    @touched = false
    plan_update = EventPlanUpdate.new(other, **@plan)
    Event.transaction do
      changes = changed_details(other).merge(moved_dates(other))
      @touched = changes.any?
      other.update!(changes)
      carry_over_cover_photo(other)
      carry_over_locations(other)
      carry_over_organizers(other)
      carry_over_shifts_and_jobs(other)
    end
    plan_update.apply!
    @updated << other if @touched
    @kept << other if @own_details
  rescue ActiveRecord::RecordInvalid # its own dates don't fit with the new ones
    @kept << other
  end

  # The new value of something the edit changed, unless the other event had its own; then nothing
  def carried(before, after, own)
    return if before == after || own == after

    if own == before
      yield after
    else
      @own_details = true
    end
  end

  def changed_details(other)
    own = details(other)
    changes = {}
    @before[:details].each do |name, before|
      # Weekly copies used to be made without the description, so an empty one isn't a choice
      theirs = (name == "description" && own[name].nil?) ? before : own[name]
      carried(before, @after[:details][name], theirs) { |value| changes[name] = value }
    end
    changes
  end

  def moved_dates(other)
    before, after, own = @before[:schedule], @after[:schedule], schedule(other)
    result = own.dup
    days = (after[:date] - before[:date]).to_i
    if days.nonzero?
      (own[:day] == before[:day]) ? result[:date] = own[:date] + days : @own_details = true
    end
    %i[time ends closes opens].each { |key| carried(before[key], after[key], own[key]) { |value| result[key] = value } }
    return {} if result == own

    {starts_at: time_on(other, result[:date], [0, result[:time]]), ends_at: time_on(other, result[:date], result[:ends]),
     rsvp_closes_at: time_on(other, result[:date], result[:closes]), rsvp_opens_at: time_on(other, result[:date], result[:opens])}
  end

  # The reverse of #offset. By the clock rather than by adding seconds to midnight, so that it's
  # right on days when the clocks change.
  def time_on(event, date, offset)
    return unless offset

    days, seconds = offset
    minutes, sec = seconds.to_i.divmod(60)
    (date + days).in_time_zone(event.unit.time_zone).change(hour: minutes / 60, min: minutes % 60, sec: sec)
  end

  # Compared by what is in the picture, as the same one may have been uploaded to several events
  def carry_over_cover_photo(other)
    carried(@before[:photo], @after[:photo], other.cover_photo.blob&.checksum) do |photo|
      @touched = true
      photo ? other.cover_photo.attach(@event.cover_photo.blob) : other.cover_photo.purge_later
    end
  end

  def carry_over_locations(other)
    own = locations(other)
    (@before[:locations].keys | @after[:locations].keys).each do |type|
      carried(@before[:locations][type], @after[:locations][type], own[type]) do |value|
        @touched = true
        existing = other.event_locations.find_by(location_type: type)
        next existing&.destroy! unless value

        (existing || other.event_locations.build(location_type: type)).update!(value)
      end
    end
  end

  # Quietly: they are told about the event that was edited
  def carry_over_organizers(other)
    before, after = @before[:organizers], @after[:organizers]
    gone = other.event_organizers.where(unit_membership_id: before - after).destroy_all
    added = (after - before - other.event_organizers.pluck(:unit_membership_id)).each do |id|
      other.event_organizers.create!(unit_membership_id: id, assigned_by: @event.current_member, skip_notification: true)
    end
    @touched ||= gone.any? || added.any?
  end

  # Each time slot and job added, changed or removed is matched to the other event's by what it was
  # before the edit. Removed ones go last, as a time slot takes the jobs it still has with it.
  def carry_over_shifts_and_jobs(other)
    @own_shifts = @before[:shifts].transform_values { |shift| other.event_shifts.find_by(shift) }
    own_jobs = @before[:jobs].transform_values { |job| find_job(other, job) }

    removed = carry_over_items(:shifts, @own_shifts) do |id, shift|
      @own_shifts[id] = other.event_shifts.find_by(shift) || add(other.event_shifts, shift)
    end
    removed += carry_over_items(:jobs, own_jobs) do |_id, job|
      next @own_details = true unless shift_known?(job)

      add(other.event_jobs, in_own_shift(job)) unless other.event_jobs.exists?(in_own_shift(job).slice(:name, :event_shift_id))
    end
    removed.each(&:destroy!)
  end

  # Changes the matches, yields what was added, and returns those to remove
  def carry_over_items(kind, matches)
    before, after = @before[kind], @after[kind]
    (before.keys | after.keys).filter_map do |id|
      next if before[id] == after[id]
      next yield(id, after[id]) && nil if before[id].nil?

      match = matches[id]
      next (@own_details = true) && nil if match.nil? || (after[id] && !shift_known?(after[id]))

      @touched = true
      next match if after[id].nil?

      match.update!(in_own_shift(after[id])) && nil
    end
  end

  def add(own, details)
    @touched = true
    own.create!(details)
  end

  def find_job(other, job)
    other.event_jobs.find_by(in_own_shift(job)) if shift_known?(job)
  end

  # Whether the other event has the time slot a job is for
  def shift_known?(details)
    details[:event_shift_id].nil? || @own_shifts[details[:event_shift_id]].present?
  end

  def in_own_shift(details)
    details[:event_shift_id] ? details.merge(event_shift_id: @own_shifts[details[:event_shift_id]].id) : details
  end
end
