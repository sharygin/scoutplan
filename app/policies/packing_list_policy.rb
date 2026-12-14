# frozen_string_literal: true

# Packing lists are shared by every event that uses them. Event organizers build them while setting
# up events (the event form links here when a unit has none yet), so they may create and edit them;
# deleting one affects every event, so that stays with admins.
class PackingListPolicy < UnitContextPolicy
  def initialize(membership, packing_list)
    super
    @membership = membership
    @packing_list = packing_list
  end

  def index?
    show?
  end

  def show?
    admin? || organizer?
  end

  def edit_rsvps?
    true
  end

  def create?
    admin? || organizer?
  end

  def new?
    create?
  end

  def edit?
    admin? || organizer?
  end

  def update?
    edit?
  end

  def destroy?
    admin?
  end
end
