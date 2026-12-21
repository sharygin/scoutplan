# frozen_string_literal: true

# Display helpers for the roster import steps
module RosterImportHelper
  ROSTER_IMPORT_STEPS = ["Upload", "Match columns", "Review changes", "Family links"].freeze

  def roster_import_steps(active)
    tag.ol(class: "flex flex-wrap gap-x-6 gap-y-2 text-sm mb-6") do
      safe_join(ROSTER_IMPORT_STEPS.each_with_index.map do |label, index|
        number = index + 1
        if number < active
          tag.li(class: "text-stone-500 flex items-center") do
            tag.i(class: "fa-solid fa-circle-check text-brand-500 mr-1") + label
          end
        elsif number == active
          tag.li(class: "font-semibold text-stone-900 dark:text-stone-100 flex items-center") do
            tag.span(number, class: "inline-flex items-center justify-center w-5 h-5 mr-1 rounded-full " \
                                    "bg-brand-500 text-white text-xs") + label
          end
        else
          tag.li(class: "text-stone-400 flex items-center") do
            tag.span(number, class: "inline-flex items-center justify-center w-5 h-5 mr-1 rounded-full " \
                                    "border border-stone-300 text-xs") + label
          end
        end
      end)
    end
  end

  # The upload and the choices made so far, carried to the next step
  def roster_import_state(import, csv_text, filename, selections: false)
    fields = [
      hidden_field_tag(:csv, Base64.strict_encode64(csv_text), id: nil),
      hidden_field_tag(:filename, filename, id: nil),
      hidden_field_tag(:default_status, import.default_status, id: nil)
    ]
    import.effective_mapping.each do |index, field|
      fields << hidden_field_tag("mapping[#{index}]", field, id: nil)
    end
    import.type_value_map.each { |value, type| fields << hidden_field_tag("type_values[#{value}]", type, id: nil) }
    import.status_value_map.each do |value, status|
      fields << hidden_field_tag("status_values[#{value}]", status, id: nil)
    end
    fields += roster_import_selections if selections
    safe_join(fields)
  end

  def roster_import_selections
    [hidden_field_tag(:reviewed, "1", id: nil)] +
      Array(params[:new_rows]).map { |key| hidden_field_tag("new_rows[]", key, id: nil) } +
      Array(params[:overwrite_rows]).map { |key| hidden_field_tag("overwrite_rows[]", key, id: nil) }
  end

  def roster_value(field, value)
    case field
    when "phone" then RosterExport.display_phone(value)
    when "status" then RosterImport::STATUS_LABELS[value]
    when "tags" then Array(value).join(", ")
    else value
    end
  end

  def roster_member_type_label(type)
    type.presence_in(RosterImport::TYPES) || "type not set"
  end

  def roster_type_options
    [["youth", "youth"], ["adult", "adult"], ["(ignore)", ""]]
  end

  def roster_status_options
    RosterImport::STATUS_LABELS.map { |status, label| [label, status] } + [["(ignore)", ""]]
  end
end
