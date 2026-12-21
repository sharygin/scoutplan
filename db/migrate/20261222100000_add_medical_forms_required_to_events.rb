# Whether attendees need their BSA Annual Health and Medical Record forms (#10). Existing events
# start off; the event form turns it on when the dates include a night.
class AddMedicalFormsRequiredToEvents < ActiveRecord::Migration[8.0]
  def change
    add_column :events, :medical_forms_required, :boolean, default: false, null: false
  end
end
