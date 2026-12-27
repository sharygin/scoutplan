# Adds a new tag to the picker on an event's or member's form. It's saved with the form.
class TagsController < UnitContextController
  def create
    authorize UnitTag
    @taggable_type = params[:taggable_type]
    @tag_name = params[:value]
    @picker = params[:picker].to_s[/\A_\d+\z/]
  end
end
