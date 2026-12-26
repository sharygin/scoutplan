# frozen_string_literal: true

# What a member's name opens on the roster (#89)
module RosterHelper
  # The profile page, for people who may edit it: a member's own, and their children's.
  # Nil for everyone else, whose names aren't links.
  def roster_profile_path(member)
    @roster_profile_ids ||= [current_member, *current_member&.children].compact.select { |relative|
      # profiles are authorized by user, not by membership
      UnitMembershipProfilePolicy.new(current_user, UnitMembershipProfile.new(relative)).index?
    }.map(&:id)
    profile_unit_member_path(current_unit, member) if @roster_profile_ids.include?(member.id)
  end
end
