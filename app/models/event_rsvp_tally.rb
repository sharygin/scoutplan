# frozen_string_literal: true

# Batch-loads the RSVP numbers the event-row dashboard tiles need.
#
# EventDashboard resolves those numbers per event, which costs six queries a row -- including
# Event#non_respondents, which loads the unit's whole active roster into Ruby to do an Array
# difference. That is fine on a single event page and ruinous on the agenda list, which renders
# every event in a ~20-month window. This computes the same figures for a whole collection in
# four queries, a few for who can be reached (#40), and one more when some of the events are for a
# group (#61). #for returns an object that quacks like EventDashboard for the tile partial.
class EventRsvpTally
  Summary = Struct.new(:acceptance_count, :declines_count, :non_respondent_count) do
    def active_count
      acceptance_count + declines_count + non_respondent_count
    end

    def accept_rate
      rate(acceptance_count)
    end

    def decline_rate
      rate(declines_count)
    end

    def non_response_rate
      1 - accept_rate - decline_rate
    end

    private

    # EventDashboard divides straight through, so a unit with no active members renders NaN%.
    def rate(count)
      active_count.zero? ? 0.0 : count / active_count.to_f
    end
  end

  EMPTY = Summary.new(0, 0, 0).freeze

  def initialize(unit, events)
    events = Array(events)
    @event_ids = events.map(&:id)
    return if @event_ids.empty?

    # Pending counts only those who can be reached, as on the dashboard (#40)
    @asked = unit.unit_memberships.status_active.where.not(id: Unit::Reachability.new(unit).unreachable_ids)
    @active_roster = @asked.count
    scope          = EventRsvp.where(event_id: @event_ids)

    @accepted  = scope.accepted_intent.group(:event_id).count
    @declined  = scope.declined_intent.group(:event_id).count

    # Responders limited to the members counted above, mirroring Event#non_respondents, which subtracts the
    # event's responders from the active roster only.
    @responded = scope.where(unit_membership_id: @asked.select(:id))
                      .distinct.group(:event_id).count(:unit_membership_id)

    @for_groups = events.select(&:for_group?).map(&:id)
    @group_pending = @for_groups.any? ? count_group_pending : {}
  end

  def for(event)
    return EMPTY if @event_ids.blank?

    Summary.new(
      @accepted[event.id]  || 0,
      @declined[event.id]  || 0,
      pending(event)
    )
  end

  private

  def pending(event)
    return @group_pending[event.id] || 0 if @for_groups.include?(event.id)

    [@active_roster - (@responded[event.id] || 0), 0].max
  end

  # For events with tags, the active members with any of them who haven't answered (Event::Invitees)
  def count_group_pending
    @asked
      .joins("JOIN taggings member_taggings ON member_taggings.taggable_id = unit_memberships.id " \
             "AND member_taggings.taggable_type = 'UnitMembership' AND member_taggings.context = 'tags'")
      .joins("JOIN tags member_tags ON member_tags.id = member_taggings.tag_id")
      .joins("JOIN tags event_tags ON lower(event_tags.name) = lower(member_tags.name)")
      .joins("JOIN taggings event_taggings ON event_taggings.tag_id = event_tags.id " \
             "AND event_taggings.taggable_type = 'Event' AND event_taggings.context = 'tags'")
      .where(event_taggings: {taggable_id: @for_groups})
      .where("NOT EXISTS (SELECT 1 FROM event_rsvps WHERE event_rsvps.unit_membership_id = unit_memberships.id " \
             "AND event_rsvps.event_id = event_taggings.taggable_id)")
      .group("event_taggings.taggable_id").distinct.count(:id)
  end
end
