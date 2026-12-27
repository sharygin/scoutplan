# frozen_string_literal: true

# The document library. Any active member can add to it. Admins look after every document, and
# members after those they uploaded.
class UnitDocumentPolicy < UnitContextPolicy
  # The documents a member gets to see
  class Scope < Scope
    def resolve
      return scope.none if user.nil?
      return scope.all if user.admin?

      seen = scope.active
      seen = seen.where(adults_only: false) unless user.adult?
      scope.where(uploader_id: user.id).or(seen)
    end
  end

  def index?
    true
  end

  def show?
    return false if @membership.nil?

    update? || (!record.expired? && (!record.adults_only? || @membership.adult?))
  end

  def create?
    @membership.present? && !@membership.status_inactive?
  end

  def update?
    admin? || uploader?
  end

  def destroy?
    update?
  end

  # Youth can't hide a document from other youth
  def restrict?
    admin? || @membership&.adult?
  end

  private

  def uploader?
    @membership.present? && record.is_a?(Document) && record.uploader_id == @membership.id
  end
end
