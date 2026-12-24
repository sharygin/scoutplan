class EventRsvpsController < EventContextController
  before_action :find_rsvp, except: [:index, :new, :create, :create_batch, :create_batch_member, :popup]

  def index
    respond_to do |format|
      format.pdf { send_event_roster }
    end
  end

  def create
    # One RSVP per person: someone who answered since the dashboard was opened is changed, not added
    member = current_unit.unit_memberships.find(params[:event_rsvp][:unit_membership_id])
    @rsvp = @event.rsvps.find_or_initialize_by(unit_membership: member)
    save_response
  end

  def popup
    @family_rsvp = FamilyRsvp.new(current_member, @event)
  end

  def edit
    @presenter = EventPresenter.new(@event, current_member)
  end

  def update
    if params[:event_rsvp][:response] == "delete"
      authorize @rsvp
      @rsvp.destroy
      render_dashboard
    else
      save_response
    end
  end

  def new
    @rsvp = @event.rsvps.new(unit_membership_id: params[:unit_membership_id])
  end

  def destroy
    authorize @rsvp
    event = @rsvp.event
    display_name = @rsvp.full_display_name
    @rsvp.destroy
    redirect_to unit_event_rsvps_path(@unit, event),
                notice: I18n.t("events.organize.confirmations.delete", name: display_name)
  end

  private

  def find_rsvp
    @rsvp = @event.rsvps.find(params[:id])
  end

  # Whoever moves the card is the respondent, so an organizer correcting a youth's own RSVP
  # settles it rather than sending it back for approval
  def save_response
    authorize @rsvp, :update?
    @rsvp.update!(response: params[:event_rsvp][:response], respondent: current_member)
    render_dashboard
  end

  def render_dashboard
    @event_dashboard = EventDashboard.new(@event.reload)
    render "event_dashboard/update"
  end

  def send_event_roster
    # pdf = Pdf::EventRoster.new(@event)
    pdf = Pdf::EventOrganizerPackage.new(@event)
    send_data pdf.render, filename: pdf.filename, type: "application/pdf", disposition: "inline"
  end
end
