class EventDashboardPolicy < UnitContextPolicy
  def initialize(membership, event_dashboard)
    super
    @membership = membership
    @event_dashboard = event_dashboard
    @event = @event_dashboard.event
  end

  def index?
    admin? || @membership.event_organizer? || @event.organizer?(@membership)
  end

  # The counts on the event page, without names: everyone when the unit shows them
  # (Unit Settings → Policies), for events they can see
  def summary?
    index? || (@event.unit.members_see_rsvp_summary? && EventPolicy.new(@membership, @event).show?)
  end
end
