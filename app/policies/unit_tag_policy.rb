# frozen_string_literal: true

# Admins look after the unit's tags. Anyone may make a new one while tagging something they can edit.
class UnitTagPolicy < UnitContextPolicy
  def manage?
    admin?
  end

  def create?
    @membership.present?
  end
end
