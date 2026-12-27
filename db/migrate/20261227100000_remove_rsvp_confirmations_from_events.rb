# Whether RSVPs are confirmed is the unit's choice now (#92). Nothing has read this since.
class RemoveRsvpConfirmationsFromEvents < ActiveRecord::Migration[8.0]
  def change
    remove_column :events, :rsvp_confirmations, :boolean, default: false, null: false
  end
end
