class MemberRelationship < ApplicationRecord
  belongs_to :parent_unit_membership, class_name: "UnitMembership"
  belongs_to :child_unit_membership, class_name: "UnitMembership"
  after_commit :update_child_contactability
  validates_uniqueness_of :parent_unit_membership, scope: :child_unit_membership
  validates_presence_of :parent_unit_membership, :child_unit_membership
  validate :cannot_self_reference
  validate :same_unit

  after_destroy :withdraw_youth_rsvps

  def cannot_self_reference
    errors.add(:parent, "can't reference itself") if parent_unit_membership == child_unit_membership
  end

  # a parent gives a child permission to RSVP, so it ends with the child's last parent
  def withdraw_youth_rsvps
    return if MemberRelationship.exists?(child_unit_membership_id: child_unit_membership_id)

    UnitMembership.where(id: child_unit_membership_id).update_all(allow_youth_rsvps: false)
  end

  def same_unit
    errors.add(:parent, "and Child must be in the same unit") unless parent_unit_membership&.unit == child_unit_membership&.unit
  end

  # A youth can only be contacted if a parent can, and that is stored on the youth. Loaded afresh, as
  # the link may be saved along with the child or go because the child does; unvalidated, as an old
  # record with something else wrong shouldn't stop the link.
  def update_child_contactability
    child = UnitMembership.find_by(id: child_unit_membership_id)
    return unless child

    child.compute_contactability
    child.save!(validate: false)
  end
end
