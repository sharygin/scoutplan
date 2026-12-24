class EventDashboardController < EventContextController
  before_action :set_dashboard

  def index
    # Opened over the schedule or the event page, X goes back to it; opened by itself, from an
    # email say, there is nothing underneath, so X goes to the event.
    @opened_over_page = turbo_frame_request?
    @return_url = (@opened_over_page && origin_path) || unit_event_path(current_unit, @event)
  end

  def history
    @versions = EventRsvp.history_for(@event)
    @members = current_unit.unit_memberships.includes(:user).index_by(&:id)
  end

  private

  def set_dashboard
    @event_dashboard = EventDashboard.new(@event)
    authorize @event_dashboard, :index?
  end

  def origin_path
    path = URI.parse(request.referer.to_s).request_uri
    path unless path.start_with?(dashboard_unit_event_path(current_unit, @event))
  rescue URI::InvalidURIError, NoMethodError
    nil
  end
end
