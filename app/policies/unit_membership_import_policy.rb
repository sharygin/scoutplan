class UnitMembershipImportPolicy < UnitContextPolicy
  # the roster holds members' contact details, so only admins see the file
  def new?
    admin?
  end

  def create?
    admin?
  end
end
