module EventDashboardHelper
  # "Jo, Eli and Max", or "Jo, Eli, Max and 4 others"
  def first_names(members, limit: 3)
    names = members.map(&:first_name)
    others = names.size - limit
    names = names.first(limit) << t("event_dashboard.changes.others", count: others) if others.positive?
    names.to_sentence(last_word_connector: " and ")
  end

  # A line of RSVP history in words, with its time: "Pat Smith changed Alex Jones from Going
  # to Declined". Nil when nothing an organizer would recognize changed.
  def rsvp_history_entry(version, members)
    changes = version.object_changes || {}
    name = ->(id) { members[id.to_i]&.display_name || t("event_dashboard.history.someone") }
    member_id = version.object&.dig("unit_membership_id") || changes["unit_membership_id"]&.last
    from, to = changes["response"]&.map { |response| rsvp_response_word(response) }

    key = case version.event
    when "create" then :created
    when "destroy" then :destroyed
    else
      if changes.key?("response") then :updated
      elsif changes.key?("note") then :note
      elsif changes.key?("event_shift_ids") then :other
      end
    end
    return unless key

    key = :"#{key}_self" if version.whodunnit.to_i == member_id.to_i

    [t("event_dashboard.history.#{key}", who: name.call(version.whodunnit), member: name.call(member_id), from: from, to: to),
      version.created_at.in_time_zone]
  end

  # A caution after a count on the dashboard, saying which minimum or maximum isn't met
  def rsvp_warning(event_dashboard, about)
    key, count = event_dashboard.warnings[about]
    return unless key

    tag.span(class: "font-medium text-amber-700 whitespace-nowrap", title: t("event_dashboard.warnings.#{key}_title", count: count)) do
      safe_join([tag.i(class: "fa-solid fa-triangle-exclamation mx-1"), t("event_dashboard.warnings.#{key}", count: count)])
    end
  end

  private

  # object_changes holds the enum's name or its number, depending on when it was written
  def rsvp_response_word(response)
    return if response.nil?

    response = EventRsvp.responses.key(response) || response
    t("event_dashboard.columns.#{response.to_s.delete_suffix("_pending")}")
  end
end
