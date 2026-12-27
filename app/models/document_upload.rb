# frozen_string_literal: true

# Adds a file to a unit's document library, unless it's too large or exactly the same as one that's there
class DocumentUpload
  SIZE_LIMIT = 100.megabytes

  attr_reader :error

  # What to say about each of these MD5 checksums that the library has already. A document this member
  # can't see isn't named.
  def self.duplicates(unit, member, checksums)
    documents = unit.documents.joins(file_attachment: :blob).with_attached_file
      .where(active_storage_blobs: {checksum: Array(checksums).compact_blank}).by_title
    documents.group_by { |document| document.file.checksum }.transform_values do |copies|
      seen = copies.find { |document| UnitDocumentPolicy.new(member, document).show? }
      seen ? I18n.t("document_library.upload_window.duplicate", title: seen.title) : I18n.t("document_library.upload_window.duplicate_unseen")
    end
  end

  def initialize(unit, member, file, details = {})
    @unit = unit
    @member = member
    @file = file
    @details = details
  end

  # Whether it was added; if not, error says why
  def save
    @error = problem
    return false if error

    document = @unit.documents.new(@details.merge(uploader: @member, file: @file))
    # its checksum is known by now, and it's stored once it's saved
    @error = self.class.duplicates(@unit, @member, [document.file.checksum]).values.first
    return false if error
    return true if document.save

    @error = document.errors.full_messages.to_sentence
    false
  end

  private

  def problem
    return I18n.t("document_library.upload_window.no_file") unless @file.respond_to?(:tempfile)

    I18n.t("document_library.upload_window.too_large") if @file.size > SIZE_LIMIT
  end
end
