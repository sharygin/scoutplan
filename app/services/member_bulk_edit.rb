# frozen_string_literal: true

# Changes or deletes several members of one unit at once, for the Members
# page's bulk edit. Only members of the unit are touched, whatever ids are
# passed. An admin can't change their own role or status or delete
# themselves, so a unit always keeps at least one admin.
class MemberBulkEdit
  Result = Struct.new(:count, :notes)

  ATTRIBUTES = {
    "member_type" => %w[youth adult],
    "role" => UnitMembership::ROLES,
    "status" => %w[active registered inactive]
  }.freeze

  def initialize(unit, actor, ids)
    @unit = unit
    @actor = actor
    @members = unit.memberships.where(id: Array(ids)).includes(:user, :tags).to_a
  end

  # Values left blank mean "no change"
  def update(attributes: {}, add_tags: "", remove_tags: [], communication: {})
    attributes = attributes.to_h.stringify_keys.select { |key, value| ATTRIBUTES[key]&.include?(value) }
    communication = communication.to_h.stringify_keys.slice("via_email", "via_sms")
      .select { |_, value| value.in?(%w[true false]) }
    add = add_tags.to_s.split(/[,;]/).map(&:strip).compact_blank.uniq(&:downcase)
    remove = Array(remove_tags).compact_blank
    notes = []

    count = ActiveRecord::Base.transaction do
      @members.count do |member|
        own = member == @actor && attributes.slice("role", "status").any?
        notes << "Your own role and status weren't changed." if own
        change(member, own ? attributes.except("role", "status") : attributes, add, remove, communication)
      end
    end

    Result.new(count, notes.uniq)
  end

  # Members who have payments or wrote messages or photos are kept, so those
  # records stay whole; they can be made Inactive instead.
  def destroy
    deleted = 0
    kept = []
    @members.each do |member|
      if (reason = blocker(member))
        kept << "#{member.full_display_name} (#{reason})"
      else
        remove(member)
        deleted += 1
      end
    end

    notes = kept.any? ? ["Not deleted: #{kept.to_sentence}. Make them Inactive instead."] : []
    Result.new(deleted, notes)
  end

  private

  def change(member, attributes, add, remove, communication)
    before = snapshot(member)
    member.assign_attributes(attributes)
    member.tag_list.add(add)
    member.tag_list.remove(remove)
    communication.each do |key, value|
      member.settings(:communication).assign_attributes(key.to_sym => value)
    end
    return false if snapshot(member) == before

    member.save!
    true
  end

  def snapshot(member)
    settings = member.settings(:communication)
    [member.member_type, member.role, member.status, member.tag_list.map(&:downcase).sort,
      settings.via_email.to_s, settings.via_sms.to_s]
  end

  def blocker(member)
    id = member.id
    return "that's you" if member == @actor
    return "has payments" if Payment.where(unit_membership_id: id).or(Payment.where(received_by_id: id)).exists?
    if Message.where(author_id: id).or(Message.where(sender_id: id)).exists? || ChatMessage.exists?(author_id: id)
      return "wrote messages"
    end

    "posted photos" if Photo.exists?(author_id: id)
  end

  # Removes the membership and everything that only means something with it.
  # Records about other members keep them: RSVPs this member made for someone
  # else become that person's own, and "confirmed by" / "assigned by" are
  # cleared. The person's account goes too when it belongs to no other unit.
  def remove(member)
    id = member.id
    ActiveRecord::Base.transaction do
      EventRsvp.where(respondent_id: id).where.not(unit_membership_id: id)
        .update_all("respondent_id = unit_membership_id")
      MemberRelationship.where(child_unit_membership_id: id).delete_all
      EventJobSignup.where(unit_membership_id: id).delete_all
      EventJobSignup.where(confirmed_by_id: id).update_all(confirmed_by_id: nil)
      EventOrganizer.where(unit_membership_id: id).delete_all
      EventOrganizer.where(assigned_by_id: id).update_all(assigned_by_id: nil)
      MessageRecipient.where(unit_membership_id: id).delete_all
      ActiveRecord::Base.connection.exec_delete(
        ActiveRecord::Base.sanitize_sql_array(["DELETE FROM rsvp_tokens WHERE unit_membership_id = ?", id])
      )

      user = member.user
      member.destroy!
      user.destroy! unless UnitMembership.exists?(user_id: user.id)
    end
  end
end
