class EventShiftMailer < ScoutplanMailer
  layout "basic_mailer"

  # To those who had picked a time slot that is cancelled, while the rest of the event is on (#101)
  def cancellation_email
    @event = params[:event]
    @unit = @event.unit
    @recipient = @member = params[:recipient]
    @wording = EventShiftCancellationWording.new(@recipient, event: @event, shifts: params[:shifts],
      people: params[:people], note: params[:note], by: params[:by])
    @card = MailEventCard.new(@event, @member)

    mail(to: @member.email, from: unit_from_address_with_name, reply_to: @event.email,
      subject: "[#{@unit.name}] #{@wording.headline}")
  end
end
