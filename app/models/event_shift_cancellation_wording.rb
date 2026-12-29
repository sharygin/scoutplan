# What someone is told when time slots they or their family picked are cancelled and the rest of the
# event is still on (#101): that first, then what it leaves each of them with, and whether anyone has
# to answer again. people: hashes of id, shifts (the names of those cancelled) and jobs (those lost)
class EventShiftCancellationWording
  include MailWording

  SCOPE = "event_shift_mailer.wording".freeze

  def initialize(recipient, event:, shifts:, people:, note: nil, by: nil)
    @recipient = recipient
    @event = event
    @shifts = shifts
    @people = people.map(&:with_indifferent_access)
    @note = note.presence
    @by = by
  end

  # "Wreath Sale: Morning is cancelled, the rest is still on"
  def headline
    t("headline", event: @event.title, shifts: @shifts.to_sentence, count: @shifts.size)
  end

  # Safe HTML
  def paragraphs
    [opening, situation, quoted_note].compact.map(&:html_safe)
  end

  def text_paragraphs
    paragraphs.map { |paragraph| MailWording.plain(paragraph) }
  end

  # What it leaves them with, for a text message
  def summary
    [MailWording.plain(situation).squish, MailWording.plain(quoted_note)].compact_blank.join(" ")
  end

  # Whether somebody has to answer again
  def answer_needed?
    @people.any? { |person| !plan(person).going? }
  end

  private

  def opening
    t("opening", name: escape(@recipient.display_first_name), shifts: sentence(@shifts, bold: true),
      noun: escape(@event.shift_noun.pluralize(@shifts.size)), count: @shifts.size)
  end

  def situation
    return own_situation(@people.first) if @people.map { |person| person[:id] } == [@recipient.id]

    @people.map { |person| family_situation(person) }.join("<br>")
  end

  def own_situation(person)
    if plan(person).going?
      lost = (t("own.#{with_shifts?(person) ? "cancelled_jobs" : "other_jobs"}", jobs: jobs(person), count: person[:jobs].size) if person[:jobs].any?)
      return [lost, t("own.still", still: still(plan(person))), (t("own.nothing_to_do") unless lost)].compact.join(" ")
    end

    [t("own.only_ones", count: person[:shifts].size), own_loss(person), own_next_step].join
  end

  def own_loss(person)
    return t("own.nothing_left") if person[:jobs].empty?
    return t("own.jobs_with_it", jobs: jobs(person), count: person[:jobs].size) if with_shifts?(person)

    t("own.jobs_lost", jobs: jobs(person))
  end

  def own_next_step
    key = if card.action then "answer_again"
    else
      @event.rsvp_open? ? "ask_a_parent" : "closed"
    end
    " #{t("own.#{key}", noun: escape(@event.shift_noun))}"
  end

  def family_situation(person)
    name = escape(member_name(person[:id]))
    if plan(person).going?
      key = person[:jobs].any? ? "family.still_without_jobs" : "family.still"
      return t(key, name: name, still: still(plan(person)), jobs: jobs(person))
    end

    had = t(person[:jobs].any? ? "family.had_with_jobs" : "family.had", name: name, shifts: sentence(person[:shifts]), jobs: jobs(person))
    "#{had} #{t(card.action ? "family.answer_again" : "family.closed", name: name, noun: escape(@event.shift_noun))}"
  end

  # Whether every job lost was for a cancelled time slot, rather than for the whole event
  def with_shifts?(person)
    person[:jobs].all? { |job| job[:shift] && @shifts.include?(job[:shift]) }
  end

  def jobs(person)
    sentence(person[:jobs].pluck(:label))
  end

  def quoted_note
    return unless @note

    note = escape(@note).gsub(/\r?\n/, "<br>")
    @by ? t("note_by", note: note, by: escape(@by.short_display_name)) : t("note", note: note)
  end

  def plan(person)
    (@plans ||= {})[person[:id]] ||= EventPlan.new(@event, person[:id])
  end

  def member_name(id)
    @event.unit.unit_memberships.find(id).display_first_name
  end

  def card
    @card ||= MailEventCard.new(@event, @recipient)
  end
end
