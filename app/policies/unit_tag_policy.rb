# frozen_string_literal: true

# Admins look after the unit's tags. Others may still make a new one while tagging something they
# can edit, unless the unit leaves that to admins.
class UnitTagPolicy < UnitContextPolicy
  def manage?
    admin?
  end

  def create?
    admin? || !@membership&.unit&.only_admins_create_tags?
  end
end
