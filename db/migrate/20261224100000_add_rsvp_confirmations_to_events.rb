# Whether each RSVP to the event is confirmed by email or text (#75). Existing events start off.
class AddRsvpConfirmationsToEvents < ActiveRecord::Migration[8.0]
  def change
    add_column :events, :rsvp_confirmations, :boolean, default: false, null: false
  end
end
