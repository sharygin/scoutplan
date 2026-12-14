class PackingListsController < UnitContextController
  before_action :find_packing_list, except: [:index, :new, :create]
  
  def index
    authorize :packing_list, :index?
  end

  def create
    authorize :packing_list, :create?
    @packing_list = current_unit.packing_lists.new(packing_list_params)
    if @packing_list.save
      redirect_to unit_packing_list_path(current_unit, @packing_list)
    else
      render :new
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
    if @packing_list.update(packing_list_params)
      redirect_to unit_packing_list_path(current_unit, @packing_list)
    else
      render :edit
    end
  end

  private

  def packing_list_params
    params.require(:packing_list).permit(:name)
  end

  def find_packing_list
    @packing_list = current_unit.packing_lists.find(params[:id])
  end
end
