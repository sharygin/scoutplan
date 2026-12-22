# frozen_string_literal: true

# What every PDF shares: Inter, emoji (drawn as pictures by prawn-emoji) and colors. Prawn's own
# Helvetica raises on anything outside Western European text, such as an emoji in an event's title.
class Pdf::Base < Prawn::Document
  COLOR_TEXT_LIGHT = "888888"
  COLOR_BRAND = "E66425"

  FONT_DIR = Rails.root.join("vendor/fonts/inter")
  FONT_FILES = {
    normal: FONT_DIR.join("Inter-Regular.ttf").to_s,
    bold: FONT_DIR.join("Inter-Bold.ttf").to_s
  }.freeze

  EMOJI_OR_CHARACTER = /#{Prawn::Emoji.regex}|./

  def initialize(options = {})
    super
    font_families.update("Inter" => FONT_FILES)
    font "Inter"
  end

  # Prawn's text method goes through here too
  def formatted_text(fragments, options = {})
    super(printable(fragments), options)
  end

  def formatted_text_box(fragments, options = {})
    super(printable(fragments), options)
  end

  private

  # Leaves out what neither Inter nor prawn-emoji can draw (Chinese and Japanese, for instance),
  # which would print as empty boxes
  def printable(fragments)
    fragments.map do |fragment|
      fragment.merge(text: fragment[:text].to_s.gsub(EMOJI_OR_CHARACTER) { |char| char if drawable?(char) })
    end
  end

  def drawable?(char)
    return font.ttf.cmap.unicode.first[char.ord].positive? if char.length == 1 && !Prawn::Emoji.regex.match?(char)

    emoji_index.include?(Prawn::Emoji::Char.new(char, font_size).codepoint)
  end

  def emoji_index
    @emoji_index ||= Prawn::Emoji::Index.new
  end
end
