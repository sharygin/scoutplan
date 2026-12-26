# Moving names between the lists on the event dashboard, and people on and off jobs, kept until the
# organizer saves (#29). Before, every drop was saved at once, and each could send a confirmation.
class EventDashboardChangesController < EventContextController
  before_action :set_changes

  # The dashboard as it would be, with one more change. Nothing is kept or sent.
  def preview
    amend
    ActiveRecord::Base.transaction do
      @changes.apply
      @event_dashboard = EventDashboard.new(@event.reload, changes: @changes)
      render
      raise ActiveRecord::Rollback
    end
  end

  def create
    ActiveRecord::Base.transaction { @changes.apply(notify: notify?) }
    @event_dashboard = EventDashboard.new(@event.reload)
  end

  private

  def set_changes
    authorize @event, :organize?
    @changes = EventDashboard::Changes.new(@event, by: current_member, **changes_params)
  end

  def changes_params
    params.permit(rsvps: {}, jobs: {}).to_h.symbolize_keys
  end

  def amend
    member_id = params[:member].to_i
    case params[:change]
    when "move" then @changes.move(member_id, params[:response])
    when "job" then @changes.put_on_job(params[:job].to_i, member_id, params[:state])
    when "undo" then @changes.undo(member_id)
    end
  end

  # On unless the organizer unticks it
  def notify?
    params[:notify] != "0"
  end
  helper_method :notify?
end
