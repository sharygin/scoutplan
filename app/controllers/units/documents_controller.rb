class Units::DocumentsController < UnitContextController
  def index
    authorize Document, policy_class: UnitDocumentPolicy
    @selected_tag = params[:tag]
    @available_tags = available_document_tags
    @home_layout = YAML.load(current_unit.settings(:documents).home_layout)
    @selected_tag = "_all" if @home_layout.blank? && @selected_tag.blank?
    set_page_and_extract_portion_from filtered_documents(@selected_tag), per_page: [25]
  end

  def create
    authorize Document, policy_class: UnitDocumentPolicy
    @can_edit = UnitDocumentPolicy.new(current_member, Document).edit?
    @documents = []
    files = params[:documents].reject(&:blank?)
    files.each { |file| @documents << current_unit.documents.create!(file: file) }
  end

  def destroy
    @document = current_unit.documents.find(params[:id])
    authorize @document, policy_class: UnitDocumentPolicy
    @document.destroy
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.remove(@document) }
    end
  end

  def batch_delete
    authorize Document, policy_class: UnitDocumentPolicy
    @document_ids = params[:document_ids].split(",")
    current_unit.documents.where(id: @document_ids).destroy_all
  end

  def batch_tag
    authorize Document, policy_class: UnitDocumentPolicy
    batch_apply_tag(:add)
  end

  def batch_untag
    authorize Document, policy_class: UnitDocumentPolicy
    batch_apply_tag(:remove)
  end

  def batch_clear_tags
    authorize Document, :batch_tag?, policy_class: UnitDocumentPolicy
    @can_edit = UnitDocumentPolicy.new(current_member, Document).edit?
    @documents = current_unit.documents.where(id: params[:document_ids].split(","))
    @documents.each do |document|
      document.document_tag_list.clear
      document.save
    end
  end

  # rubocop:disable Metrics/AbcSize
  def batch_apply_tag(operation)
    @document_ids = params[:document_ids].split(",")
    @documents = current_unit.documents.where(id: @document_ids)
    @tag_name = params[:tag_name]
    @can_delete = UnitDocumentPolicy.new(current_member, Document).destroy?
    @documents.each do |document|
      document.document_tag_list.add(@tag_name) if operation == :add
      document.document_tag_list.remove(@tag_name) if operation == :remove
      document.save
    end
  end
  # rubocop:enable Metrics/AbcSize

  private

  def available_document_tags
    ActsAsTaggableOn::Tagging.joins(:tag)
                             .where(context: "document_tags", tenant: current_unit.id)
                             .pluck(Arel.sql("DISTINCT tags.name"))
                             .sort
  end

  def filtered_documents(tag)
    scope = current_unit.documents.includes(file_attachment: :blob)
                        .order("active_storage_blobs.filename ASC")
    if tag == "_untagged"
      scope = scope.left_joins(:taggings).where(taggings: { id: nil })
    elsif tag.present? && tag != "_all"
      scope = scope.tagged_with(tag)
    end
    scope.all
  end
end
