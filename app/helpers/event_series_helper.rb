module EventSeriesHelper
  # What saving did to the rest of a series: "2 other events were updated too. Jan 19 kept details
  # of its own."
  def series_notice(update, added)
    parts = [t("events.form.series.saved")]
    if update
      parts << t("events.form.series.updated", count: update.updated.size)
      dates = update.kept.map { |event| event.starts_at.strftime("%b %-d") }.to_sentence
      parts << t("events.form.series.kept", dates: dates, count: update.kept.size) if update.kept.any?
    end
    parts << t("events.form.series.added", count: added.size) if added.any?
    parts.join(" ")
  end
end
