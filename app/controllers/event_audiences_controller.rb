# Who would be asked to an event with the tags picked in its form so far (#61)
class EventAudiencesController < UnitContextController
  layout false

  def show
    @event = params[:event_id] ? current_unit.events.find(params[:event_id]) : current_unit.events.new
    authorize @event, :edit?
    @event.assign_attributes(tag_list: Array(params[:tags]).compact_blank, requires_rsvp: params[:requires_rsvp] == "true")
  end
end
