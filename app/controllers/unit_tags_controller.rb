# frozen_string_literal: true

# The tag manager in Unit Setup (#63)
class UnitTagsController < UnitContextController
  before_action -> { authorize UnitTag, :manage? }
  before_action :find_tag, only: [:edit, :update, :destroy]

  def index
    @tags = current_unit.unit_tags.alphabetical
    @usage = UnitTag.usage(current_unit)
  end

  def new
    @tag = current_unit.unit_tags.new
  end

  def edit
  end

  def create
    @tag = current_unit.unit_tags.new(tag_params)
    return render turbo_stream: turbo_stream.update("modal", partial: "new"), status: :unprocessable_entity unless @tag.save

    redirect_to unit_unit_tags_path(current_unit), notice: t("unit_tags.notices.created", name: @tag.name)
  end

  def update
    @tag.assign_attributes(tag_params)
    @twin = current_unit.unit_tags.where.not(id: @tag.id).named(@tag.name).first
    return merge_into_twin if @twin && params[:merge]
    return render :edit, status: :unprocessable_entity unless @tag.save

    redirect_to unit_unit_tags_path(current_unit), notice: t("unit_tags.notices.updated", name: @tag.name)
  end

  def destroy
    @tag.destroy!
    redirect_to unit_unit_tags_path(current_unit), notice: t("unit_tags.notices.deleted", count: 1)
  end

  # Merges or deletes the tags ticked in the list
  def bulk
    tags = current_unit.unit_tags.where(id: params[:tag_ids])
    notice, alert = (params[:operation] == "merge") ? merge(tags) : delete(tags)
    redirect_to unit_unit_tags_path(current_unit), notice: notice, alert: alert
  end

  def creation
    current_unit.settings(:tags).update!(only_admins_create: params.require(:settings)[:only_admins_create].to_s)
    redirect_to unit_unit_tags_path(current_unit), notice: t("unit_tags.notices.creation")
  end

  private

  def merge(tags)
    return [nil, t("unit_tags.notices.pick_two")] if tags.size < 2

    merged = UnitTag.merge(current_unit, tags, params[:name])
    return [nil, merged.errors.full_messages.to_sentence] if merged.errors.any?

    [t("unit_tags.notices.merged", count: tags.size, name: merged.name), nil]
  end

  def delete(tags)
    count = UnitTag.transaction { tags.each(&:destroy!).size }
    [t("unit_tags.notices.deleted", count: count), nil]
  end

  def merge_into_twin
    merged = UnitTag.merge(current_unit, [@twin, @tag.reload], @twin.name)
    redirect_to unit_unit_tags_path(current_unit), notice: t("unit_tags.notices.merged", count: 2, name: merged.name)
  end

  def find_tag
    @tag = current_unit.unit_tags.find(params[:id])
  end

  def tag_params
    params.require(:unit_tag).permit(:name, :color).tap { |tag| tag[:color] = tag[:color].presence }
  end
end
