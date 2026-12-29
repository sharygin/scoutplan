# Unit Settings → Automated Messages
module AutomatedMessagesHelper
  MESSAGE_ICONS = {
    digest: "fa-calendar-week",
    rsvp_nag: "fa-bell",
    rsvp_last_call: "fa-hourglass-half",
    rsvp_confirmation: "fa-circle-check",
    event_reminders: "fa-hand-point-ribbon",
    rsvp_approval: "fa-user-check",
    event_cancelled: "fa-calendar-xmark",
    shift_cancelled: "fa-clock",
    job: "fa-hand",
    organizer: "fa-clipboard-user",
    message: "fa-envelope",
    sign_in: "fa-key"
  }.freeze

  # A message's icon and name, in the :controlled or :also_sent table
  def message_name(table, key)
    icon = tag.i(class: "fa-solid fa-fw shrink-0 mr-1 text-stone-500 #{MESSAGE_ICONS.fetch(key)}", "aria-hidden": true)
    name = tag.span(t("settings.automated_messages.#{table}.#{key}.name"))
    tag.span(safe_join([icon, name]), class: "inline-flex items-baseline")
  end
end
