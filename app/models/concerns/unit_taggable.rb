# frozen_string_literal: true

# For what can have a unit's tags: a tag used for the first time joins the unit's list (#63).
module UnitTaggable
  extend ActiveSupport::Concern

  included do
    after_save :register_unit_tags
  end

  def unit_for_tags
    unit
  end

  private

  def register_unit_tags
    names = self.class.tag_types.select { |type| tag_list_cache_set_on(type) }.flat_map { |type| tag_list_on(type) }
    UnitTag.register(unit_for_tags, names) if names.any? && unit_for_tags
  end
end
