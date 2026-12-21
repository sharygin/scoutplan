# events.send_reminder has existed since 2022 but nothing read it, so every row holds the default
# true. It becomes the per-event reminder choice (#8): true sends, false doesn't, and NULL follows
# the event's category. Existing rows become NULL so each event keeps doing what it does today
# (the category decides) until someone sets it on the event form.
class LetEventsFollowCategoryReminders < ActiveRecord::Migration[8.0]
  def up
    change_column_null :events, :send_reminder, true
    change_column_default :events, :send_reminder, from: true, to: nil
    execute "UPDATE events SET send_reminder = NULL"
  end

  def down
    execute <<~SQL
      UPDATE events SET send_reminder = COALESCE(event_categories.send_reminders, TRUE)
      FROM event_categories WHERE event_categories.id = events.event_category_id
    SQL
    execute "UPDATE events SET send_reminder = TRUE WHERE send_reminder IS NULL"
    change_column_default :events, :send_reminder, from: nil, to: true
    change_column_null :events, :send_reminder, false
  end
end
