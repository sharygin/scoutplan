# Who an event is for (#61). A tag on a person is a group they're in, and a tag on an event is its
# audience: members with any of its tags are asked to RSVP. An event without tags is for everyone, and
# one whose tags nobody has asks nobody. Nothing is hidden from the rest, and they may still RSVP.
module Event::Invitees
  extend ActiveSupport::Concern

  # The tags as they are on this object, saved or not. Uses the loaded tags where there are some, so
  # that a page of events doesn't look them up one by one.
  def group_names
    tag_list_cache_set_on("tags") ? tag_list.to_a : tags.map(&:name)
  end

  def for_group?
    group_names.any?
  end

  # The active members asked to RSVP, who are Pending until they do
  def asked_members
    members = unit.unit_memberships.status_active
    for_group? ? members.with_any_tag(group_names) : members
  end

  # Those asked and, for a group, the parents of the youth among them: who gets the event's messages
  def told_members
    return asked_members.to_a unless for_group?

    asked = asked_members.includes(:user).to_a
    parents = MemberRelationship.where(child_unit_membership_id: asked.select(&:youth?).map(&:id))
    asked | UnitMembership.excluding_inactive.includes(:user).where(id: parents.select(:parent_unit_membership_id)).to_a
  end

  # For an active member
  def asks?(member)
    !for_group? || asked_ids.include?(member.id)
  end

  def tells?(member)
    asks?(member) || member.children.any? { |child| child.youth? && asks?(child) }
  end

  private

  def asked_ids
    @asked_ids ||= {}
    @asked_ids[group_names.sort] ||= asked_members.ids.to_set
  end
end
