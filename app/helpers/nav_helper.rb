# frozen_string_literal: true

module NavHelper
  # The menus' cache key has to change whenever anything they show does. Keyed on the membership
  # alone, a menu cached before a Flipper switch, a permission or the unit changed kept being served.
  # The user is in it for the name at the top, and for joining or leaving a unit (a membership
  # touches its user); the user's units for the names in "Switch units".
  def nav_cache_key
    @nav_cache_key ||= begin
      flags = %i[inbox planner messages].map { |flag| Flipper.enabled?(flag, current_member) }
      unread = flags.first ? current_member.notifications.unread.count : 0

      [current_member, current_unit, flags, unread, policy(:message).new?,
        current_unit.documents.any?, current_member.user, current_member.user.units]
    end
  end

  # "Alex R." => "AR"
  def nav_initials(member)
    words = member.short_display_name.split
    [words.first, (words.last if words.many?)].compact.map { |word| word[0] }.join.upcase
  end
end
