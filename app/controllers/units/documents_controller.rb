# frozen_string_literal: true

# The unit's document library
class Units::DocumentsController < UnitContextController
  include ActiveStorage::SetCurrent

  before_action :find_document, only: [:preview, :update, :destroy]

  def index
    authorize Document, policy_class: UnitDocumentPolicy
    @home_layout = home_layout
    return render :home if @home_layout && params[:tag].blank?

    @documents = library.with_attached_file.includes(:document_tags, uploader: :user).by_title.to_a
  end

  # A picture of its first page
  def preview
    return head :not_found unless @document.file.attached? && @document.file.representable?

    redirect_to @document.file.representation(resize_to_limit: [300, 300]).processed.url, allow_other_host: true
  end

  def new
    authorize Document, policy_class: UnitDocumentPolicy
  end

  # The upload window asks about its files before sending them
  def duplicates
    authorize Document, :create?, policy_class: UnitDocumentPolicy
    render json: DocumentUpload.duplicates(current_unit, current_member, params[:checksums])
  end

  # One file. The upload window sends them one at a time, then returns to the library, which shows the
  # notice for all of them.
  def create
    authorize Document, policy_class: UnitDocumentPolicy
    upload = DocumentUpload.new(current_unit, current_member, params.dig(:document, :file), document_params(Document).to_h)
    if upload.save
      flash[:notice] = t("document_library.notices.uploaded", count: params[:uploaded].to_i.clamp(0, 10_000) + 1)
      head :created
    else
      flash.keep
      render json: {error: upload.error}, status: :unprocessable_entity
    end
  end

  # Opens the ticked documents for editing: one by itself, or several together
  def edit_selected
    authorize Document, :index?, policy_class: UnitDocumentPolicy
    bulk_edit = DocumentBulkEdit.new(current_unit, current_member, params[:document_ids])
    case bulk_edit.documents.size
    when 0 then head :no_content
    when 1 then open_window "edit", document: bulk_edit.documents.first
    else open_window "bulk_edit", documents: bulk_edit.documents
    end
  end

  def update
    return back_to_library(t("document_library.notices.updated", count: 1)) if @document.update(document_params(@document))

    open_window "edit", status: :unprocessable_entity, document: @document
  end

  def destroy
    @document.destroy!
    back_to_library t("document_library.notices.deleted", count: 1)
  end

  def bulk_update
    authorize Document, :index?, policy_class: UnitDocumentPolicy
    count = DocumentBulkEdit.new(current_unit, current_member, params[:document_ids]).update(
      visibility: params[:visibility], expires: params[:expires], expires_on: params[:expires_on],
      add_tags: params.dig(:document, :tag_list), remove_tags: params[:remove_tags]
    )
    back_to_library t("document_library.notices.updated", count: count)
  end

  def bulk_destroy
    authorize Document, :index?, policy_class: UnitDocumentPolicy
    count = DocumentBulkEdit.new(current_unit, current_member, params[:document_ids]).destroy
    back_to_library t("document_library.notices.deleted", count: count)
  end

  private

  # What this member gets to see of it
  def library
    UnitDocumentPolicy::Scope.new(current_member, current_unit.documents).resolve
  end

  def find_document
    @document = current_unit.documents.find(params[:id])
    authorize @document, (action_name == "preview") ? :show? : nil, policy_class: UnitDocumentPolicy
  end

  def document_params(document)
    allowed = [:title, :expires_on, {tag_list: []}]
    allowed << :adults_only if UnitDocumentPolicy.new(current_member, document).restrict?
    params.require(:document).permit(allowed)
  end

  def open_window(partial, status: :ok, **locals)
    render turbo_stream: turbo_stream.update("modal", partial: "units/documents/#{partial}", locals: locals), status: status
  end

  # What the unit has laid out for the library's home page, if it has one
  def home_layout
    YAML.safe_load(current_unit.settings(:documents).home_layout.to_s).presence
  end

  def back_to_library(notice)
    redirect_to unit_documents_path(current_unit, tag: ("_all" if home_layout)), notice: notice, status: :see_other
  end
end
