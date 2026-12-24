class PackingListsController < UnitContextController
  before_action :find_packing_list, except: [:index, :new, :create]

  def index
    authorize :packing_list, :index?
  end

  def create
    authorize :packing_list, :create?
    @packing_list = current_unit.packing_lists.new(packing_list_params)
    saved = @packing_list.save
    respond_to do |format|
      format.html { saved ? redirect_to(unit_packing_list_path(current_unit, @packing_list)) : render(:new, status: :unprocessable_entity) }
      format.json { render_for_event_form(saved) }
    end
  end

  def destroy
    authorize @packing_list
    if @packing_list.destroy
      redirect_to unit_packing_lists_path(current_unit)
    else
      render :show
    end
  end

  def new
    authorize :packing_list, :new?
    @packing_list = PackingList.new
  end

  def show
    authorize @packing_list
  end

  def edit
    authorize @packing_list
  end

  def update
    authorize @packing_list
    saved = @packing_list.update(packing_list_params)
    respond_to do |format|
      format.html { saved ? redirect_to(unit_packing_list_path(current_unit, @packing_list)) : render(:edit, status: :unprocessable_entity) }
      format.json { render_for_event_form(saved) }
    end
  end

  private

  def packing_list_params
    params.require(:packing_list).permit(:name, :items_text)
  end

  # Lists can be made and edited from the event form, which stays open meanwhile (#32): it gets the
  # rows it shows for the list
  def render_for_event_form(saved)
    return render json: {error: @packing_list.errors.full_messages.to_sentence}, status: :unprocessable_entity unless saved

    event = current_unit.events.find_by(id: params[:event_id])
    render json: %w[chip option].to_h { |part|
      [part, render_to_string(partial: "events/partials/form/packing_list_#{part}", formats: [:html],
        locals: {packing_list: @packing_list, event: event, selected: true})]
    }
  end

  def find_packing_list
    @packing_list = current_unit.packing_lists.find(params[:id])
  end
end
