# Events that repeat weekly. Each one is an event of its own, copied from the first and pointing to
# it with series_parent_id; the first points nowhere.
class EventSeries
  # Far more than the form offers, which stops at the end of the season
  MAX_WEEKS = 104

  class << self
    def create_with(from_event, repeats_until: nil, repeat_count: nil)
      repeat_count ||= (repeats_until.to_date - from_event.starts_at.to_date).to_i / 7
      repeat_count.times { |index| copy(from_event, index + 1) }
    end

    # Adds weeks after the last event of an event's series, or starts a series from an event on its
    # own, up to and including the week of the given date. Returns the new events.
    def extend_from(event, repeats_until:)
      last = (event.series? ? event.series.maximum(:starts_at) : event.starts_at).to_date
      final = repeats_until.to_date.end_of_week

      (1..MAX_WEEKS).map { |weeks| [weeks, (event.starts_at + weeks.weeks).to_date] }
        .select { |_weeks, date| date > last && date <= final }
        .map { |weeks, _date| copy(event, weeks) }
    end

    # The events of a new series are made while the first is still being saved, before its cover photo
    # has been stored, so they are given it afterwards. They share one copy of the picture, which
    # is only deleted once no event uses it.
    def share_cover_photo(event)
      return unless event.cover_photo.attached?

      event.later_in_series.each { |later| later.cover_photo.attach(event.cover_photo.blob) }
    end

    private

    # Everything that describes the event, some weeks later: not its RSVPs, job volunteers or files.
    # RSVPs close as long before each event as they do before the original.
    def copy(event, weeks)
      copy = event.dup # with its locations: see Event#initialize_copy
      copy.assign_attributes(
        starts_at: event.starts_at + weeks.weeks,
        ends_at: event.ends_at + weeks.weeks,
        rsvp_closes_at: event.read_attribute(:rsvp_closes_at)&.advance(weeks: weeks),
        rsvp_opens_at: event.rsvp_opens_at&.advance(weeks: weeks),
        series_parent_id: event.series_parent_id || event.id,
        repeats: nil, repeats_until: nil, event_organizer_unit_membership_ids: nil,
        token: Event.generate_unique_secure_token, uuid: SecureRandom.uuid, rsvps_updated_at: nil,
        description: event.description.body, tag_list: event.tag_list
      )
      shifts = event.event_shifts.map { |shift| [shift, copy.event_shifts.build(name: shift.name)] }
      event.event_jobs.each do |job|
        _, shift = shifts.find { |original, _| original == job.event_shift }
        copy.event_jobs.build(**job.slice(:name, :needed, :audience, :position).symbolize_keys, event_shift: shift)
      end
      copy.cover_photo = event.cover_photo.blob if event.cover_photo.attached? && event.cover_photo.blob.persisted?
      copy.save!
      copy_organizers(event, copy)
      copy
    end

    # An event being created hasn't saved its organizers yet, only been given who they'll be. They
    # hear about that event; a message for every week of it as well would be too many.
    def copy_organizers(event, copy)
      ids = event.event_organizer_unit_membership_ids&.compact_blank.presence || event.event_organizers.pluck(:unit_membership_id)
      event.unit.unit_memberships.where(id: ids).find_each do |member|
        copy.event_organizers.create!(unit_membership: member, assigned_by: event.current_member, skip_notification: true)
      end
    end
  end
end
