# Jobs an event needs filled (#4): a driver or two, a cashier. Members going to the event
# volunteer for one when they RSVP; an organizer confirms volunteers, or assigns someone going.
class CreateEventJobs < ActiveRecord::Migration[8.0]
  def change
    create_table :event_jobs do |t|
      t.references :event, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :needed, null: false, default: 1
      t.string :audience, null: false, default: "anyone"
      t.integer :position, null: false, default: 0
      t.timestamps
    end

    create_table :event_job_signups do |t|
      t.references :event_job, null: false, foreign_key: true
      t.references :unit_membership, null: false, foreign_key: true
      t.datetime :confirmed_at
      t.references :confirmed_by, foreign_key: {to_table: :unit_memberships}
      t.timestamps
    end
    add_index :event_job_signups, [:event_job_id, :unit_membership_id], unique: true
  end
end
