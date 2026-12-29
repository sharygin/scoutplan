# What an email about someone's jobs on an event says (#101): which they are now on, which they no
# longer are and why, and what hasn't changed. released: hashes from EventJobNotice.released
class EventJobWording
  include MailWording

  SCOPE = "event_job_mailer.wording".freeze

  def initialize(event, member, confirmed: [], released: [], by: nil)
    @event = event
    @member = member
    @confirmed = confirmed
    @released = released.map(&:with_indifferent_access)
    @by = by
  end

  def subject
    values = {unit: @event.unit.name, event: @event.title, count: [@confirmed.size, @released.size].max}
    t("#{kind}.subject", jobs: (@confirmed.presence || lost).to_sentence, **values)
  end

  def html
    [t("greeting", name: escape(@member.display_first_name)), body, question].join(" ").html_safe
  end

  def text
    MailWording.plain(html)
  end

  # Whether they might want to answer again
  def answerable?
    !plan.going?
  end

  private

  def kind
    return @released.any? ? :changed : :confirmed if @confirmed.any?
    return plan.rsvp ? :not_going : :cleared unless plan.going?

    left_shifts.any? ? :left_shift : :released
  end

  def body
    values = {confirmed: sentence(@confirmed, bold: true), released: sentence(lost, bold: true),
              shifts: sentence(left_shifts, bold: true), still: still(plan, except: @confirmed),
              by: escape(@by&.short_display_name)}
    key = (kind == :confirmed && @by.nil?) ? "confirmed.body_alone" : "#{kind}.body"
    values[:count] = @released.size if kind == :released
    t(key, **values)
  end

  def question
    (kind == :confirmed) ? t("confirmed.change", count: @confirmed.size) : t("question")
  end

  def lost
    @released.pluck(:label)
  end

  # The time slots of lost jobs they no longer go to, though they are still going to the event
  def left_shifts
    going_to = plan.shifts.map(&:id)
    @released.select { |job| job[:shift_id] && going_to.any? && going_to.exclude?(job[:shift_id]) }.pluck(:shift).uniq
  end

  def plan
    @plan ||= EventPlan.new(@event, @member.id)
  end
end
