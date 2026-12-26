# Which of a unit's members the app can't ask anything (#40): nobody would get the message. An adult
# needs contact details and email or text switched on. A youth goes by their parents, who get the
# youth's messages too. Worked out from the details themselves, for the whole unit in a few queries,
# as the contactable columns can be out of date.
class Unit::Reachability
  def initialize(unit)
    @unit = unit
  end

  def unreachable?(member)
    reasons.key?(member.id)
  end

  # :no_details, :switched_off, :no_parents or :parents; nil for someone who can be reached
  def reason(member)
    reasons[member.id]
  end

  def unreachable_ids
    reasons.keys
  end

  private

  def reasons
    @reasons ||= members.values.filter_map { |member| [member.id, reason_for(member)] if reason_for(member) }.to_h
  end

  def reason_for(member)
    return own_reason(member) unless member.youth?

    parents = parent_ids.fetch(member.id, []).filter_map { |id| members[id] }
    return :no_parents if parents.empty?

    :parents if parents.all? { |parent| own_reason(parent) }
  end

  def own_reason(member)
    email = member.email.present? && !member.anonymous_email?
    phone = member.phone.present?
    return :no_details unless email || phone

    by_email = email && member.prefers_contact?(via: :email)
    by_text = phone && member.prefers_contact?(via: :sms)
    :switched_off if !by_email && !by_text
  end

  def members
    @members ||= @unit.unit_memberships.excluding_inactive.includes(:user, :setting_objects).index_by(&:id)
  end

  def parent_ids
    @parent_ids ||= MemberRelationship.where(child_unit_membership_id: members.keys)
      .pluck(:child_unit_membership_id, :parent_unit_membership_id)
      .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
  end
end
