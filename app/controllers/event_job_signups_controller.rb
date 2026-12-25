# Organizers putting people on an event's jobs from the dashboard (#4): confirm a volunteer,
# assign anyone else, un-confirm, or take someone off.
class EventJobSignupsController < EventContextController
  before_action :authorize_organizer

  # Assign: confirms someone, whether or not they volunteered. Someone who hasn't answered is marked
  # going; someone who said Regrets has to change their answer first.
  def create
    job = @event.event_jobs.find(params[:event_job_id])
    member = current_unit.unit_memberships.find(params[:unit_membership_id])
    return head :unprocessable_entity unless job.open_to?(member) && going_or_marked_going?(member)

    signup = job.signups.find_or_initialize_by(unit_membership: member)
    signup.confirm!(current_member) unless signup.confirmed?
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

  # Going to an event with time slots means picking some, so there an answer has to come first.
  def going_or_marked_going?(member)
    rsvp = @event.rsvps.find_by(unit_membership: member)
    return rsvp.going? if rsvp
    return false if @event.shifts? || !member.status_active?

    @event.rsvps.create(unit_membership: member, respondent: current_member, response: "accepted").persisted?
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
