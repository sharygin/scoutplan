# frozen_string_literal: true

# A unit's tags (#63). The tags table is shared by every unit and has no color, and a tag existed
# for a unit only while something used it.
class CreateUnitTags < ActiveRecord::Migration[8.0]
  def up
    create_table :unit_tags do |t|
      t.references :unit, null: false, foreign_key: true
      t.string :name, null: false
      t.string :color
      t.timestamps
    end
    add_index :unit_tags, "unit_id, lower(name)", unique: true, name: "index_unit_tags_on_unit_id_and_lower_name"

    # Documents were filed under the id of whatever they're attached to, which for an event's
    # documents isn't a unit's
    execute <<~SQL.squish
      UPDATE taggings SET tenant = events.unit_id::text
      FROM documents JOIN events ON events.id = documents.documentable_id
      WHERE taggings.taggable_type = 'Document' AND taggings.taggable_id = documents.id
        AND documents.documentable_type = 'Event'
    SQL
    execute <<~SQL.squish
      UPDATE taggings SET tenant = events.unit_id::text
      FROM documents JOIN event_rsvps ON event_rsvps.id = documents.documentable_id
        JOIN events ON events.id = event_rsvps.event_id
      WHERE taggings.taggable_type = 'Document' AND taggings.taggable_id = documents.id
        AND documents.documentable_type = 'EventRsvp'
    SQL
    # Tags given before units were recorded on them
    {"Event" => "events", "UnitMembership" => "unit_memberships"}.each do |type, table|
      execute <<~SQL.squish
        UPDATE taggings SET tenant = #{table}.unit_id::text FROM #{table}
        WHERE taggings.tenant IS NULL AND taggings.taggable_type = '#{type}' AND taggings.taggable_id = #{table}.id
      SQL
    end
    execute <<~SQL.squish
      INSERT INTO unit_tags (unit_id, name, created_at, updated_at)
      SELECT DISTINCT units.id, tags.name, now(), now()
      FROM taggings JOIN tags ON tags.id = taggings.tag_id JOIN units ON units.id::text = taggings.tenant
      WHERE taggings.taggable_type IN ('Document', 'Event', 'UnitMembership')
      ON CONFLICT DO NOTHING
    SQL
  end

  def down
    drop_table :unit_tags
  end
end
