class FamilyRsvpsController < EventContextController
  layout "modal"

  before_action :find_unit_membership

  def new
    @family_rsvp = FamilyRsvp.new(@member, @event)
    authorize @family_rsvp
  end

  def create
    @rsvps = []

    params[:unit_memberships]&.each do |unit_membership_id, rsvp_attributes|
      process_params(unit_membership_id.to_i, rsvp_attributes)
    end

    @event_dashboard = EventDashboard.new(@event)
  end

  def show
    @family_rsvp = FamilyRsvp.new(@member, @event)
  end

  private

  def delete_rsvp(unit_membership_id)
    @event.rsvps.find_by(unit_membership_id: unit_membership_id)&.destroy
  end

  def process_params(unit_membership_id, rsvp_attributes)
    if rsvp_attributes[:response] == "nil"
      delete_rsvp(unit_membership_id)
      return
    end

    rsvp = @event.rsvps.find_or_initialize_by(unit_membership_id: unit_membership_id)
    rsvp.assign_attributes(
      respondent: current_member,
      response:   rsvp_attributes[:response],
      note:       params[:note]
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
