# Organizers putting people on an event's jobs from the dashboard (#4): confirm a volunteer,
# assign anyone going, un-confirm, or take someone off.
class EventJobSignupsController < EventContextController
  before_action :authorize_organizer

  # Assign: confirms someone going, whether or not they volunteered.
  def create
    job = @event.event_jobs.find(params[:event_job_id])
    member = @event.rsvps.accepted_intent.find_by!(unit_membership_id: params[:unit_membership_id]).unit_membership
    signup = job.signups.find_or_initialize_by(unit_membership: member)
    signup.assign_attributes(confirmed_at: Time.current, confirmed_by: current_member) unless signup.confirmed?
    signup.save if job.open_to?(member)
    respond
  end

  def update
    if ActiveModel::Type::Boolean.new.cast(params[:confirmed])
      signup.confirm!(current_member) unless signup.confirmed?
    else
      signup.unconfirm!
    end
    respond
  end

  def destroy
    signup.destroy
    respond
  end

  private

  def authorize_organizer
    authorize @event, :organize?
  end

  def signup
    @signup ||= EventJobSignup.joins(:event_job).where(event_jobs: {event_id: @event.id}).find(params[:id])
  end

  def respond
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("event_jobs_dashboard",
          partial: "event_jobs/dashboard", locals: {event: @event.reload})
      end
      format.html { redirect_to dashboard_unit_event_path(current_unit, @event) }
    end
  end
end
