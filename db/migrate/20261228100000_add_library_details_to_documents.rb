# A library document's own title, who added it, and who sees it for how long (#7, #50, #62)
class AddLibraryDetailsToDocuments < ActiveRecord::Migration[8.0]
  def up
    change_table :documents, bulk: true do |t|
      t.string :title
      t.boolean :adults_only, null: false, default: false
      t.date :expires_on
      t.references :uploader, foreign_key: {to_table: :unit_memberships, on_delete: :nullify}
      t.string :share_token
    end

    # Existing documents have been known by their file's name, without its extension
    execute <<~SQL.squish
      UPDATE documents
      SET title = COALESCE(NULLIF(regexp_replace(blobs.filename, '\\.[^.]*$', ''), ''), blobs.filename)
      FROM active_storage_attachments attachments
      JOIN active_storage_blobs blobs ON blobs.id = attachments.blob_id
      WHERE attachments.record_type = 'Document' AND attachments.name = 'file'
        AND attachments.record_id = documents.id
    SQL
    execute "UPDATE documents SET share_token = replace(gen_random_uuid()::text, '-', '')"

    change_column_null :documents, :share_token, false
    add_index :documents, :share_token, unique: true
  end

  def down
    change_table :documents, bulk: true do |t|
      t.remove_references :uploader, foreign_key: {to_table: :unit_memberships}
      t.remove :title, :adults_only, :expires_on, :share_token
    end
  end
end
