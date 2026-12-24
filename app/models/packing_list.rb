# Things to bring, made once and used by any number of events (Event#packing_list_ids).
class PackingList < ApplicationRecord
  # what separates an item from its note, and what a pasted list may start its lines with
  NOTE_SEPARATOR = /\s+[-–—]\s+/
  BULLET = /\A\s*(?:[-*•–]\s+)?(?:\[[ xX]?\]\s*)?/

  belongs_to :unit
  has_many :packing_list_items, -> { order(:id) }, dependent: :destroy

  validates :name, presence: true
  # only for new ones: lists that already share a name can still be edited
  validates :name, uniqueness: {scope: :unit_id, case_sensitive: false}, on: :create

  after_save :save_items_text, if: -> { @items_text }

  # The items as text, one per line, with any note after a dash (#32)
  def items_text
    packing_list_items.map { |item| [item.name, item.description&.squish.presence].compact.join(" - ") }.join("\n")
  end

  attr_writer :items_text

  # The other events using this list, which change along with it
  def other_events(event)
    unit.events.where("? = ANY(packing_list_ids)", id).where.not(id: event&.id)
  end

  private

  # Items are listed in the order they were made, so the lines are written over them in order
  def save_items_text
    lines = @items_text.lines.map { |line| line.sub(BULLET, "").strip }.reject(&:blank?)
    @items_text = nil
    return if lines == items_text.lines(chomp: true)

    items = packing_list_items.reload.to_a
    notes = items.to_h { |item| [[item.name, item.description&.squish.presence], item.description] }
    lines.each_with_index do |line, index|
      name, note = line.split(NOTE_SEPARATOR, 2)
      item = items[index] || packing_list_items.build
      item.update!(name: name, description: notes.fetch([name, note], note)) # keeps a note's line breaks
    end
    items.drop(lines.size).each(&:destroy!)
    packing_list_items.reset
  end
end
