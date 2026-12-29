# For emails whose sentences depend on who reads them: puts them together as HTML, from a locale file,
# with the names in them escaped, and gives the same as plain text.
module MailWording
  # HTML to what it says, for plain-text emails and texts
  def self.plain(html)
    CGI.unescapeHTML(html.to_s.gsub("<br>", "\n").gsub(%r{</?b>}, ""))
  end

  private

  def sentence(names, bold: false)
    names.map { |name| bold ? "<b>#{escape(name)}</b>" : escape(name) }.to_sentence
  end

  def escape(text)
    ERB::Util.html_escape(text)
  end

  # Values are already HTML
  def t(key, **values)
    I18n.t("#{self.class::SCOPE}.#{key}", **values)
  end

  # "still going to Afternoon, and still on as Greeter (Afternoon)": what a change leaves someone with
  def still(plan, except: [])
    jobs = plan.confirmed_jobs.map(&:label) - except
    place = escape(plan.destination)
    return I18n.t("event_plan.still_going", place: place) if jobs.empty?

    I18n.t("event_plan.still_going_with_jobs", place: place, jobs: sentence(jobs))
  end
end
