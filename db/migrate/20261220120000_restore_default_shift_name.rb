# frozen_string_literal: true

# The event form always sent shift_name "shifts", whatever the set was called, and its Rename
# button never worked, so every "shifts" on record came from that, not from an organizer (#69).
# Put them back to the column's default.
class RestoreDefaultShiftName < ActiveRecord::Migration[8.0]
  def up
    execute "UPDATE events SET shift_name = 'Time slots' WHERE shift_name = 'shifts'"
  end

  def down
    # Nothing to undo: "shifts" was never anyone's choice
  end
end
