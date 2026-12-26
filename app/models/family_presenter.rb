# frozen_string_literal: true

# methods for displaying family information
class FamilyPresenter
  include ApplicationHelper

  # With an event, only those it asks to RSVP count (#61)
  def initialize(member, event = nil)
    @member = member
    @family = @member.family(include_self: :prepend)
    @family = @family.select { |relative| event.asks?(relative) } if event
  end

  def active
    @family.select(&:status_active?)
  end

  def active_member_names
    active.map { |m| m.display_first_name(@member) }
  end

  def active_member_names_list
    active_member_names.to_grammatical_list
  end
end
