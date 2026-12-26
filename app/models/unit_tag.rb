# frozen_string_literal: true

# One of a unit's tags for its members, events and documents (#63). What is tagged with it is kept by
# acts-as-taggable-on, whose tags are shared by every unit, so renaming, merging and deleting here
# move or remove this unit's taggings and leave other units' alone.
class UnitTag < ApplicationRecord
  # Hue and saturation. ApplicationHelper#tag_colors makes the shades from them.
  COLORS = {
    "red" => [0, 90], "orange" => [24, 100], "amber" => [42, 100], "lime" => [85, 90], "green" => [140, 80],
    "teal" => [174, 90], "sky" => [200, 100], "blue" => [220, 100], "indigo" => [245, 90],
    "purple" => [275, 90], "pink" => [325, 90], "gray" => [30, 6]
  }.freeze

  # What can be tagged, and what its counts are called in unit_tags.usage
  USED_ON = {"UnitMembership" => "members", "Event" => "events", "Document" => "documents"}.freeze

  belongs_to :unit

  normalizes :name, with: ->(name) { name.squish }
  # "feather", from "fa-feather" or "fa-solid fa-feather" too
  normalizes :icon, with: ->(icon) { icon.downcase.split.last&.delete_prefix("fa-") }

  validates :name, presence: true, length: {maximum: 100}, uniqueness: {scope: :unit_id, case_sensitive: false}
  validates :name, format: {without: /[,"]/, message: :no_commas_or_quotes}
  validates :color, inclusion: {in: COLORS.keys}, allow_nil: true
  validates :icon, format: {with: /\A[a-z0-9-]+\z/, message: :no_icon_name}, length: {maximum: 50}, allow_nil: true

  before_destroy { taggings.each(&:destroy!) }

  scope :alphabetical, -> { order(Arel.sql("lower(unit_tags.name)")) }
  scope :named, ->(name) { where("lower(unit_tags.name) = ?", name.to_s.squish.downcase) }

  class << self
    # Adds to a unit's tags any of these it doesn't have yet
    def register(unit, names)
      known = unit.unit_tags.pluck(:name).map(&:downcase)
      new_names = names.reject { |name| known.include?(name.downcase) }.uniq(&:downcase)
      insert_all(new_names.map { |name| {unit_id: unit.id, name: name} }) if new_names.any?
    end

    # How many of each kind of thing have each tag: {"hawk patrol" => {"UnitMembership" => 8}}
    def usage(unit)
      ActsAsTaggableOn::Tagging.joins(:tag).where(tenant: unit.id.to_s)
        .group("lower(tags.name)", :taggable_type).count
        .each_with_object({}) { |((name, type), count), usage| (usage[name] ||= {})[type] = count }
    end

    # What an event's audience can be picked from: all but those that only label documents (#61)
    def for_audiences(unit)
      usage = usage(unit)
      unit.unit_tags.alphabetical.reject { |tag| usage[tag.name.downcase]&.keys == ["Document"] }
    end

    # Turns tags into one with this name, and returns it. A tag that already has the name joins in.
    # A name that isn't valid changes nothing: see the returned tag's errors.
    def merge(unit, tags, name)
      tags = (tags.to_a + unit.unit_tags.named(name).to_a).uniq
      kept = tags.find { |tag| tag.name.casecmp?(name.to_s.squish) } || tags.first
      color = kept.color || tags.filter_map(&:color).first
      icon = kept.icon || tags.filter_map(&:icon).first
      transaction do
        (tags - [kept]).each { |tag| kept.absorb(tag) }
        raise ActiveRecord::Rollback unless kept.update(name: name, color: color, icon: icon)
      end
      kept
    end
  end

  after_update -> { retag(from: name_before_last_save, to: name) }, if: :saved_change_to_name?

  def taggings(of: name)
    ActsAsTaggableOn::Tagging.joins(:tag).where(tenant: unit_id.to_s).where("lower(tags.name) = ?", of.downcase)
      .readonly(false)
  end

  def absorb(other)
    other.delete
    retag(from: other.name, to: name)
  end

  private

  def retag(from:, to:)
    rename_in_documents_layout(from, to)
    tag = ActsAsTaggableOn::Tag.named(from).first
    return if tag.nil?

    target = ActsAsTaggableOn::Tag.named(to).first
    if (target.nil? || target == tag) && ours_alone?(tag)
      tag.update!(name: to)
    elsif target != tag
      move(taggings(of: from).to_a, target || ActsAsTaggableOn::Tag.create!(name: to))
    end
  end

  def ours_alone?(tag)
    ActsAsTaggableOn::Tagging.where(tag_id: tag.id).where("tenant IS DISTINCT FROM ?", unit_id.to_s).none?
  end

  def move(taggings, target)
    taggings.each do |tagging|
      same_thing = tagging.slice(:taggable_type, :taggable_id, :context, :tagger_type, :tagger_id)
      if ActsAsTaggableOn::Tagging.exists?(tag_id: target.id, **same_thing.symbolize_keys)
        tagging.destroy!
      else
        tagging.update!(tag: target)
      end
    end
  end

  # The document library's home page can feature a tag's latest document
  def rename_in_documents_layout(from, to)
    layout = YAML.safe_load(unit.settings(:documents).home_layout.to_s)
    return unless layout.is_a?(Array)

    featured = layout.select { |element| element.is_a?(Hash) && element["tag"].to_s.casecmp?(from) }
    return if featured.empty?

    featured.each { |element| element["tag"] = to }
    unit.settings(:documents).update!(home_layout: layout.to_yaml)
  end
end
