# frozen_string_literal: true

# Controls for the Members page's bulk edit panel
module MemberBulkEditHelper
  # A row of buttons that starts on "No change" (a blank value)
  def bulk_edit_choices(name, options)
    choices = [["No change", ""]] + options
    tag.div(class: "inline-flex flex-wrap rounded border border-paper-400 overflow-hidden text-xs",
      role: "radiogroup") do
      safe_join(choices.each_with_index.map do |(label, value), index|
        tag.label(class: "px-2.5 py-1.5 cursor-pointer bg-white hover:bg-paper-100 " \
                         "has-[:checked]:bg-brand-500 has-[:checked]:text-white " \
                         "#{"border-l border-paper-400" if index.positive?}") do
          radio_button_tag(name, value, index.zero?, class: "sr-only", id: nil) + label
        end
      end)
    end
  end

  def bulk_edit_row(label, &block)
    tag.div(class: "flex flex-col md:flex-row md:items-center gap-1 md:gap-4 py-2") do
      tag.div(label, class: "md:w-40 shrink-0 text-sm font-medium") + tag.div(class: "flex-1", &block)
    end
  end
end
