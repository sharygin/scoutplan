# What an RSVP confirmation says to one recipient (#75): whose answer it is, what they answered and,
# for a youth's RSVP, who has yet to approve it. The HTML and plain-text emails both use it.
class EventRsvpConfirmationWording
  SCOPE = "event_rsvp_confirmation_mailer.event_rsvp_confirmation".freeze

  attr_reader :rsvp, :recipient

  def initialize(rsvp, recipient)
    @rsvp = rsvp
    @recipient = recipient
  end

  def greeting
    return t("received_for", member: member.first_name) unless own?
    return t("received") if rsvp.self_responded? || rsvp.respondent.nil?

    t("received_from", respondent: rsvp.respondent.first_name)
  end

  # Safe HTML with the names in it escaped
  def answer_html
    values = {event: rsvp.event.title, member: member.first_name}.transform_values { |value| ERB::Util.html_escape(value) }
    t("#{own? ? "you" : "other"}.#{rsvp.response}_html", **values).html_safe
  end

  # Without the markup, for plain text
  def answer
    t("#{own? ? "you" : "other"}.#{rsvp.response}_html", event: rsvp.event.title, member: member.first_name).gsub(%r{</?b>}, "")
  end

  def approver?
    rsvp.pending_approval? && rsvp.approvers.include?(recipient)
  end

  def approval
    return unless rsvp.pending_approval?
    return t("wait", approvers: names(rsvp.approvers)) unless approver?

    others = rsvp.approvers - [recipient]
    others.any? ? t("approve_with", others: names(others)) : t("approve")
  end

  # Where to be and whom to ask, for someone who is going
  def places
    return [] unless going?

    departure, arrival = %i[departure arrival].map { |type| rsvp.event.find_location(type) }
    return [] unless departure

    [["depart", departure], ["arrive", arrival]].filter_map do |key, location|
      t(key, place: [location.name, location.address].compact_blank.uniq.join(", ")) if location
    end
  end

  def contacts
    going? ? rsvp.event.organizers.map(&:unit_membership) - [recipient] : []
  end

  def going?
    rsvp.accepted? || rsvp.accepted_pending?
  end

  private

  def own?
    recipient == member
  end

  def member
    rsvp.unit_membership
  end

  def names(members)
    members.map(&:first_name).to_grammatical_list(conjunction: "or")
  end

  def t(key, **values)
    I18n.t("#{SCOPE}.#{key}", name: recipient.first_name, **values)
  end
end
