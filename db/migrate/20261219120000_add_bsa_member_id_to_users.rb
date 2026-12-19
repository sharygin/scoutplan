# frozen_string_literal: true

# The member's BSA ID, for looking them up on my.scouting.org or in Scoutbook
class AddBsaMemberIdToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :bsa_member_id, :string
  end
end
