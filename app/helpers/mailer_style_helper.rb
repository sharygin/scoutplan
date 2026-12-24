# Inline styles for emails, which can't use the site's stylesheet (#75). Tables, plain colors and no
# images, so they read the same everywhere.
module MailerStyleHelper
  MAIL_COLORS = {paper: "#FBFAF7", line: "#E0DBD3", ink: "#1A1816", muted: "#6E6A63", orange: "#E66425",
                 link: "#BC521E", red: "#b91c1c", green: "#15803d"}.freeze
  MAIL_FONT = "Inter, ui-sans-serif, system-ui, -apple-system, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif".freeze

  # How each kind of answer is marked; plain characters rather than emoji or images
  MAIL_RESPONSES = {going: ["\u2713", :green], not_going: ["\u2715", :red], unknown: ["?", :muted]}.freeze

  def mail_color(name)
    MAIL_COLORS.fetch(name)
  end

  def mail_link_style
    "color: #{mail_color(:link)}; text-decoration: underline; text-decoration-color: #{mail_color(:orange)};"
  end

  def mail_p_style
    "margin: 0 0 14px;"
  end

  # Solid for the one thing still to do, outlined for the rest
  def mail_button_style(solid: true)
    colors = solid ? "background-color: #{mail_color(:orange)}; color: #ffffff;" : "background-color: #ffffff; color: #{mail_color(:link)};"
    "display: inline-block; padding: 5px 14px; border: 1px solid #{mail_color(:orange)}; border-radius: 4px; #{colors} " \
      "font-size: 15px; line-height: 1.4; font-weight: 600; text-decoration: none; white-space: nowrap;"
  end

  # "Sam Ortega: sam@example.org, (503) 555-0142", both linked
  def mail_contact(member)
    ways = [mail_to(member.email, nil, style: mail_link_style)]
    ways << phone_to(member.phone, member.phone.phony_formatted(country_code: "US"), style: mail_link_style) if member.phone.present?
    safe_join(["#{member.display_name}: ", safe_join(ways, ", ")])
  end

  # The mark, color and wording for one family member's answer
  def mail_response(member)
    kind = case member.response.to_s
    when "accepted", "accepted_pending" then :going
    when "declined", "declined_pending" then :not_going
    else :unknown
    end
    mark, color = MAIL_RESPONSES.fetch(kind)
    [mark, mail_color(color), t("events.my_rsvps.responses.#{member.response}")]
  end
end
