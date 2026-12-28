class Document < ApplicationRecord
  TITLE_LENGTH = 100

  belongs_to :documentable, polymorphic: true
  belongs_to :document_type, optional: true
  # Unknown for documents from before uploaders were kept, and once the member is deleted
  belongs_to :uploader, class_name: "UnitMembership", optional: true
  has_one_attached :file
  # Its link in the library, which opens the file for anyone who has it
  has_secure_token :share_token

  acts_as_taggable_on :document_tags
  acts_as_taggable_tenant :tags_unit_id
  include UnitTaggable

  # The tag picker knows everything's tags by this name
  alias_method :tag_list, :document_tag_list
  alias_method :tag_list=, :document_tag_list=

  normalizes :title, with: ->(title) { title.squish }
  before_validation :title_after_file, on: :create

  # A title from before there was a limit can stay
  validates :title, presence: true, length: {maximum: TITLE_LENGTH}, if: -> { in_library? && title_changed? }

  # A document counts through the date it expires on, in the unit's time zone
  scope :active, -> { where(expires_on: nil).or(where(expires_on: Date.current..)) }
  scope :by_date, -> { order(Arel.sql("COALESCE(documents.document_date, documents.created_at) DESC")) }
  scope :by_title, -> { order(Arel.sql("LOWER(documents.title), documents.id")) }

  # Belongs to the unit itself, not to an event or an RSVP
  def in_library?
    documentable_type == "Unit"
  end

  def expired?
    expires_on.present? && expires_on < Date.current
  end

  def extension
    file.filename.extension
  end

  # What a downloaded copy is called
  def download_name
    ActiveStorage::Filename.new([title, extension].compact_blank.join("."))
  end

  # The unit itself, or that of the event or RSVP this is attached to
  def unit_for_tags
    case documentable
    when Unit then documentable
    when EventRsvp then documentable.event.unit
    else documentable&.unit
    end
  end

  def tags_unit_id
    unit_for_tags&.id
  end

  private

  def title_after_file
    self.title = file.filename.base.first(TITLE_LENGTH) if title.blank? && file.attached?
  end
end
