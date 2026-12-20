# frozen_string_literal: true

module EventsHelper
  RSVP_GLYPH_CLASSES = { nil => "ghost", "accepted" => "hiking", "declined" => "couch" }.freeze
  RSVP_GLYPH_COLORS = { nil => "text-gray-100", "accepted" => "text-green-500", "declined" => "text-red-500" }.freeze
  MAP_BASE_URL = "https://www.google.com/maps/"
  APPLE_MAPS_URL = "https://maps.apple.com/"
  CLASS_GLYPH_WRAPPER = "event-category-glyph"

  # given an Event, return a FontAwesome-formatted <i> tag corresponding to
  # the associated EventCategory
  def glyph_tag(event, **options)
    style = options[:exclude_color] ? "" : "color:#{event&.category&.color}"
    classes = "fa-solid mr-1 fa-fw fa-#{event&.category&.glyph} #{options[:classes]}}"

    content_tag(:span, class: CLASS_GLYPH_WRAPPER) do
      content_tag(
        :i,
        nil,
        class: classes,
        style: style,
        title: event&.event_category&.name
      )
    end
  end

  # rubocop:disable Metrics/AbcSize
  def row_classes(event)
    result = []
    result << "event-past" if event.ends_at.past?
    result << "event-future" if event.starts_at > 3.months.from_now
    result << "event-rsvp"   if event.requires_rsvp
    result << "event-draft"  if event.draft?
    result << "event-cancelled" if event.cancelled?
    result << "event-next" if event == event.unit.next_event

    result.join(" ")
  end
  # rubocop:enable Metrics/AbcSize

  # given an EventRsvp object, return a fully-formed span tag containing the correct
  # FontAwesome glphy
  def rsvp_glyph_tag(member, rsvp)
    glyph_class = RSVP_GLYPH_CLASSES[rsvp&.response]
    text_color = RSVP_GLYPH_COLORS[rsvp&.response]
    title_tag = rsvp.nil? ? "unknown" : rsvp.response
    first_name = member.display_first_name

    content_tag(
      :span,
      class: "span.rsvp-response.rsvp-unknown.#{text_color}",
      title: "#{first_name}: " + t("rsvp_#{title_tag}")
    ) do
      content_tag(:i, nil, class: "fad fa-#{glyph_class}")
    end
  end

  # given an Event, return an appropriate pill_tag, if needed
  def event_badge(event)
    if event.cancelled?
      pill_tag("Cancelled", "bg-red-500 text-white font-bold uppercase tracking-wider")
    elsif event.draft?
      pill_tag("Draft", "bg-white text-sky-500 border border-sky-500 font-bold uppercase tracking-wider")
    end
  end

  # given an Event, generate a Google Maps URL. Assumes the Event has
  # at least a destination
  # a Google Maps link for the event: directions when it has a departure point and
  # somewhere to go, otherwise a search for where it happens. Uses the Maps URLs
  # API (api=1), which phones open in the Maps app.
  def event_map_url(event)
    departure, stops = event_map_route(event)
    return google_map_search_url(stops.first || departure) if departure.blank? || stops.empty?

    google_map_directions_url(departure, stops)
  end

  # the same link for Apple Maps, which the event page swaps in on iPhones and
  # iPads (map_link_controller.js). Apple Maps links can't hold stops along the
  # way, so directions go from the departure point straight to the last stop.
  def event_apple_map_url(event)
    departure, stops = event_map_route(event)
    params = if departure.blank? || stops.empty?
               { q: stops.first || departure }
             else
               { saddr: departure, daddr: stops.last }
             end
    "#{APPLE_MAPS_URL}?#{params.to_query}"
  end

  # the same pair of links for one place, as on its address-book page
  def location_map_url(location)
    google_map_search_url(location.map_query)
  end

  def location_apple_map_url(location)
    "#{APPLE_MAPS_URL}?#{{ q: location.map_query }.to_query}"
  end

  # where the event starts from, if anywhere, and where it goes, in order
  def event_map_route(event)
    [
      event.find_location(:departure)&.map_query,
      %i[arrival activity].filter_map { |type| event.find_location(type)&.map_query }
    ]
  end

  def google_map_directions_url(origin, stops)
    params = { api: 1, origin: origin, destination: stops.last }
    params[:waypoints] = stops[0...-1].join("|") if stops.size > 1
    "#{MAP_BASE_URL}dir/?#{params.to_query}"
  end

  def google_map_search_url(query)
    "#{MAP_BASE_URL}search/?#{{ api: 1, query: query }.to_query}"
  end

  def link_name(url)
    return "Zoom" if zoom_link?(url)

    "Link"
  end

  def zoom_link?(url)
    url =~ %r{https://.*\.zoom.us/j/.*}
  end

  # Whether the signed-in member is one of +event+'s organizers (#68). One query a request,
  # however many event rows ask.
  def organizing?(event)
    @organized_event_ids ||= current_member ? current_member.event_organizers.pluck(:event_id).to_set : Set.new
    @organized_event_ids.include?(event.id)
  end
end
