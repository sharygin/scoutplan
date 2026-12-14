# frozen_string_literal: true

# Youth protection for messages. When a youth is among the recipients or is the author, a message
# may only be sent if its recipients include a parent or guardian of one of those youth, or at least
# two active adults. A parent writing only to their own family (their children and their children's
# other parents) is exempt.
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
    return true if recipients.any? { |member| guardian_ids.include?(member.id) }

    recipients.count { |member| member.adult? && member.status_active? } >= 2
  end

  private

  def youth
    @youth ||= (recipients.select(&:youth?) + [author].select(&:youth?)).uniq
  end

  def guardian_ids
    @guardian_ids ||= MemberRelationship.where(child_unit_membership_id: youth.map(&:id)).pluck(:parent_unit_membership_id)
  end
end
