# frozen_string_literal: true

# Youth protection for messages. When a youth is among the recipients or is the author, a message
# may only be sent if every one of those youth has one of their own parents on it (as a recipient,
# or as the sender), or if at least two active adults are on it, counting an active adult sender.
# A parent writing only to their own family (their children and their children's other parents)
# is exempt.
#
# The address book adds parents as recipients when a youth is picked, and a youth's message starts
# with their parents as recipients; those chips can be removed, and this check is what's enforced
# when the message is sent or scheduled.
class Message::YouthProtection
  attr_reader :author, :recipients

  def initialize(author:, recipients:)
    @author = author
    @recipients = recipients.compact.uniq
  end

  # the author, their children, and their children's other parents; empty for someone with no children
  def self.family_ids(member)
    child_ids = MemberRelationship.where(parent_unit_membership_id: member.id).pluck(:child_unit_membership_id)
    return [] if child_ids.empty?

    co_parent_ids = MemberRelationship.where(child_unit_membership_id: child_ids).pluck(:parent_unit_membership_id)
    [member.id, *child_ids, *co_parent_ids].uniq
  end

  def self.family_only?(author, recipients)
    family = family_ids(author)
    family.any? && recipients.any? && recipients.all? { |member| family.include?(member.id) }
  end

  def satisfied?
    return true if self.class.family_only?(author, recipients)
    return true if youth.empty?
    return true if every_youth_has_a_parent?

    on_message.count { |member| member.adult? && member.status_active? } >= 2
  end

  private

  # recipients and the sender
  def on_message
    @on_message ||= (recipients + [author]).uniq
  end

  def youth
    @youth ||= on_message.select(&:youth?)
  end

  def every_youth_has_a_parent?
    present = on_message.map(&:id)
    parents = MemberRelationship.where(child_unit_membership_id: youth.map(&:id))
      .pluck(:child_unit_membership_id, :parent_unit_membership_id)
      .group_by(&:first)
    youth.all? { |member| parents.fetch(member.id, []).any? { |(_, parent_id)| present.include?(parent_id) } }
  end
end
