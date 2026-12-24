class FamilyRsvpsController < EventContextController
  layout "modal"

  before_action :find_unit_membership

  def new
    @family_rsvp = FamilyRsvp.new(@member, @event)
    authorize @family_rsvp
  end

  def create
    authorize FamilyRsvp.new(@member, @event), :show?
    return reject_closed if rsvps_closed_to_member?

    return reject_missing_medical_forms_acknowledgement if medical_forms_acknowledgement_missing?

    @rsvps = []

    params[:unit_memberships]&.each do |unit_membership_id, rsvp_attributes|
      process_params(unit_membership_id.to_i, rsvp_attributes)
    end

    @event_dashboard = EventDashboard.new(@event)
    process_event_jobs
  end

  def show
    @family_rsvp = FamilyRsvp.new(@member, @event)
    authorize @family_rsvp
  end

  private

  # A page left open past the deadline can still send its form; organizers can change RSVPs any time.
  def rsvps_closed_to_member?
    @event.rsvp_deadline_passed? && !policy(@event).organize?
  end

  def reject_closed
    head :unprocessable_entity
  end

  # Events needing medical form C ask whoever marks someone Going! to tick the acknowledgement
  # (#10, events/_medical_forms_acknowledgement). The sheet makes the box required; this catches
  # a submission without it.
  def medical_forms_acknowledgement_missing?
    return false unless @event.medical_forms_acknowledgement?

    going = params[:unit_memberships]&.values&.any? { |attributes| attributes[:response] == "accepted" }
    going && params[:medical_forms_acknowledged] != "1"
  end

  def reject_missing_medical_forms_acknowledgement
    render turbo_stream: turbo_stream.update("medical_forms_ack_error", t("medical_forms_acknowledgement.missing")),
      status: :unprocessable_entity
  end

  # Jobs each person offers to help with (#4), sent as event_jobs[member id][] = job ids. Runs
  # after the RSVPs are saved: only someone now going can be on a job (Regrets has already taken
  # them off), a job confirmed by an organizer stays as it is, and a job already filled takes
  # no new volunteers.
  def process_event_jobs
    return unless params[:event_jobs].respond_to?(:each_pair)

    family_ids = @member.family(include_self: true).map(&:id)
    jobs = @event.event_jobs.includes(:signups).to_a

    params[:event_jobs].each_pair do |member_id, job_ids|
      member_id = member_id.to_i
      next unless family_ids.include?(member_id)
      next unless @event.rsvps.find_by(unit_membership_id: member_id)&.going?

      wanted = Array(job_ids).map(&:to_i)
      jobs.each do |job|
        signup = job.signup_for(member_id)
        if wanted.include?(job.id)
          job.signups.create(unit_membership_id: member_id) if signup.nil? && !job.filled?
        elsif signup && !signup.confirmed?
          signup.destroy
        end
      end
    end
  end

  def delete_rsvp(unit_membership_id)
    rsvp = @event.rsvps.find_by(unit_membership_id: unit_membership_id)
    rsvp.destroy if rsvp && policy(rsvp).update?
  end

  def process_params(unit_membership_id, rsvp_attributes)
    if rsvp_attributes[:response] == "nil"
      delete_rsvp(unit_membership_id)
      return
    end

    rsvp = @event.rsvps.find_or_initialize_by(unit_membership_id: unit_membership_id)
    rsvp.assign_attributes(
      respondent: current_member,
      response: rsvp_attributes[:response],
      note: params[:note]
    )

    # On a shift event, Going! carries the time slots picked, and needs at least one; the form
    # asks before sending, so one without is left as it was. Regrets clears them. (#69)
    if @event.shifts?
      shift_ids = (rsvp_attributes[:response] == "accepted") ? requested_shift_ids(rsvp_attributes) : []
      return if rsvp_attributes[:response] == "accepted" && shift_ids.empty?

      rsvp.event_shift_ids = shift_ids
    end

    @rsvps << rsvp if rsvp.changed? && rsvp.save
  end

  # Only this event's shifts, whatever the form sent
  def requested_shift_ids(rsvp_attributes)
    Array(rsvp_attributes[:event_shift_ids]).map(&:to_i) & @event.event_shift_ids
  end

  def find_unit_membership
    @member =
      if params[:unit_membership_id].present?
        current_unit.unit_memberships.find(params[:unit_membership_id])
      else
        current_member
      end
  end
end
