# frozen_string_literal: true

# When only admins may create a unit's tags, drops new ones that others send (#63)
module LimitsNewTags
  private

  def permitted_tags(names)
    return names if policy(UnitTag).create?

    known = current_unit.unit_tags.pluck(:name).map(&:downcase)
    names.select { |name| name.blank? || known.include?(name.squish.downcase) }
  end
end
