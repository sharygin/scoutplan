# frozen_string_literal: true

# Changes or deletes several of a unit's library documents at once. Only those the member may change
# are touched, whatever ids are passed.
class DocumentBulkEdit
  attr_reader :documents

  def initialize(unit, member, ids)
    @member = member
    @documents = unit.documents.where(id: Array(ids)).with_attached_file.includes(:document_tags).by_title
      .select { |document| UnitDocumentPolicy.new(member, document).update? }
  end

  # Values left blank mean "no change". Returns how many documents were changed.
  def update(visibility: nil, expires: nil, expires_on: nil, add_tags: [], remove_tags: [])
    changes = {}
    changes[:adults_only] = visibility == "adults" if visibility.in?(%w[everyone adults]) && restrict?
    changes[:expires_on] = nil if expires == "never"
    changes[:expires_on] = expires_on if expires == "date" && expires_on.present?

    Document.transaction do
      documents.count { |document| change(document, changes, tags(add_tags), tags(remove_tags)) }
    end
  end

  def destroy
    documents.each(&:destroy!).size
  end

  private

  def restrict?
    UnitDocumentPolicy.new(@member, Document).restrict?
  end

  def tags(names)
    Array(names).compact_blank
  end

  def change(document, changes, add, remove)
    before = document.tag_list.sort
    document.assign_attributes(changes)
    document.tag_list.add(add)
    document.tag_list.remove(remove)
    return false if !document.has_changes_to_save? && document.tag_list.sort == before

    document.save!
  end
end
