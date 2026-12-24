class FamilyRsvpPolicy < UnitContextPolicy
  attr_accessor :membership, :family_rsvp

  def initialize(membership, family_rsvp)
    super
    @membership = membership
    @family_rsvp = family_rsvp
    @event = @family_rsvp.event
  end

  def new?
    create?
  end

  # Opening or answering for a family: their own, or any as an organizer
  def show?
    family_rsvp.unit_membership == @membership ||
      EventPolicy.new(@membership, @event).organize? ||
      @membership.children.include?(family_rsvp.unit_membership)
  end

  def create?
    rsvp = EventRsvp.new(event: @event, unit_membership: @membership)
    EventRsvpPolicy.new(@membership, rsvp).create?
  end
end
