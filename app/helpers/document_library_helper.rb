# frozen_string_literal: true

# For the document library's page and its edit windows
module DocumentLibraryHelper
  FILTER_PILL = "block text-sm cursor-pointer rounded-full border whitespace-nowrap px-2 py-0.5 " \
    "aria-pressed:bg-paper-900 aria-pressed:border-transparent aria-pressed:text-paper-100 " \
    "bg-paper-100 border-paper-300 text-paper-800 not-aria-pressed:hover:bg-paper-200 group/pill"

  # One of the buttons that show only some documents. A nil tag is all of them, and "" those with none.
  def library_filter(label, tag, selected:)
    button_tag(type: "button", class: FILTER_PILL, aria: {pressed: selected == tag},
      data: {document_library_target: "filter", action: "document-library#filter", tag: tag.to_json}) do
      safe_join([label, " ", content_tag(:span, nil, data: {count: true},
        class: "text-xs inline-block rounded-full px-1.5 py-0.5 bg-paper-200 text-paper-800 " \
          "group-aria-pressed/pill:bg-paper-700 group-aria-pressed/pill:text-paper-100")])
    end
  end

  def manage_document?(document)
    UnitDocumentPolicy.new(current_member, document).update?
  end

  # "Oct 14 by Dana Whitfield", with the year if it isn't this one
  def document_added(document)
    added = document.created_at.to_date
    date = l(added, format: (added.year == Date.current.year) ? "%b %-d" : "%b %-d, %Y")
    return date if document.uploader.nil?

    t("document_library.added_by", date: date, name: document.uploader.full_display_name)
  end

  # A label beside its control, or above it on a phone
  def document_field(label, id: nil, &block)
    tag.div(class: "flex flex-col md:flex-row md:items-start gap-1 md:gap-4 py-2.5") do
      safe_join([label_tag(id, label, class: "md:w-28 shrink-0 text-sm font-medium md:pt-1.5"),
        tag.div(class: "flex-1 min-w-0", &block)])
    end
  end

  # The same, smaller, for a file in the upload window
  def upload_field(label, id: nil, &block)
    tag.div(class: "flex items-start gap-3 py-1.5") do
      safe_join([label_tag(id, label, class: "w-16 shrink-0 text-xs font-medium text-stone-600 pt-1"),
        tag.div(class: "flex-1 min-w-0", &block)])
    end
  end

  def adults_only_label
    safe_join([tag.i(class: "fa-regular fa-user mr-1"), t("document_library.adults_only")])
  end
end
