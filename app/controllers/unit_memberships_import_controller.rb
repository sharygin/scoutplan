# frozen_string_literal: true

# Roster download, and the upload steps: match columns, review changes, family
# links, import. The uploaded file travels between steps in a hidden field, so
# nothing is stored until the last step saves it.
class UnitMembershipsImportController < UnitContextController
  before_action :authorize_import
  rescue_from RosterImport::Error, with: :start_over

  # GET /u/:unit_id/members/import
  def new
    page_title current_unit.name, "Import / export roster"
  end

  # GET /u/:unit_id/members/export.csv
  def export
    roster = RosterExport.new(current_unit)
    send_data roster.to_csv, filename: roster.filename, type: "text/csv"
  end

  # POST /u/:unit_id/members/import/match
  def match
    if params[:roster_file].present?
      @csv_text = RosterImport.read_upload(params[:roster_file].read)
      @filename = params[:roster_file].original_filename
    elsif params[:csv].blank?
      raise RosterImport::Error, "Choose a CSV file to upload."
    end
    build_import
    page_title current_unit.name, "Match columns"
  end

  # POST /u/:unit_id/members/import/review
  def review
    build_import
    if (errors = @import.mapping_errors).any?
      flash.now[:alert] = errors.to_sentence
      return render :match, status: :unprocessable_entity
    end

    page_title current_unit.name, "Review changes"
  end

  # POST /u/:unit_id/members/import/links
  def links
    build_import
    @suggestions = @import.link_suggestions(new_rows: new_rows)
    @counts = @import.counts(new_rows: new_rows, overwrite_rows: overwrite_rows)
    page_title current_unit.name, "Family links"
  end

  # POST /u/:unit_id/members/import
  def create
    build_import
    result = @import.apply!(new_rows: new_rows, overwrite_rows: overwrite_rows, links: Array(params[:links]))
    flash[:notice] = summary(result)
    redirect_to unit_members_path(current_unit), status: :see_other
  rescue ActiveRecord::RecordInvalid => e
    flash[:alert] = "Nothing was imported: #{e.record.class.model_name.human} #{e.message.downcase}"
    redirect_to import_unit_members_path(current_unit), status: :see_other
  end

  def pundit_user
    current_member
  end

  private

  def authorize_import
    authorize :unit_membership_import, :create?
  end

  def start_over(error)
    flash[:alert] = error.message
    redirect_to import_unit_members_path(current_unit), status: :see_other
  end

  def build_import
    @csv_text ||= decoded_csv
    @filename ||= params[:filename].to_s
    raise RosterImport::Error, "Upload the roster again." if @csv_text.blank?

    @import = RosterImport.new(
      current_unit, @csv_text,
      mapping: params[:mapping]&.to_unsafe_h,
      default_status: params[:default_status].to_s,
      type_values: params[:type_values]&.to_unsafe_h || {},
      status_values: params[:status_values]&.to_unsafe_h || {}
    )
    @import.table
  end

  def decoded_csv
    return if params[:csv].blank?

    Base64.strict_decode64(params[:csv]).force_encoding(Encoding::UTF_8)
  rescue ArgumentError
    nil
  end

  def new_rows
    Array(params[:new_rows]).map(&:to_s)
  end

  def overwrite_rows
    Array(params[:overwrite_rows]).map(&:to_s)
  end

  def summary(result)
    parts = []
    parts << "#{result[:created]} new #{"member".pluralize(result[:created])} added" if result[:created].positive?
    parts << "#{result[:updated]} #{"member".pluralize(result[:updated])} updated" if result[:updated].positive?
    parts << "#{result[:linked]} family #{"link".pluralize(result[:linked])} added" if result[:linked].positive?
    parts.any? ? "Roster imported: #{parts.to_sentence}." : "Roster imported: nothing needed changing."
  end
end
