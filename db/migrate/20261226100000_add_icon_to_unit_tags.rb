# frozen_string_literal: true

# The name of a Font Awesome icon to show in place of the usual tag (#61)
class AddIconToUnitTags < ActiveRecord::Migration[8.0]
  def change
    add_column :unit_tags, :icon, :string
  end
end
