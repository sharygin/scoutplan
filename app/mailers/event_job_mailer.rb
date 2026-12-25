class EventJobMailer < ScoutplanMailer
  layout "basic_mailer"

  def confirmation_email
    @signup = params[:event_job_signup]
    @job = @signup.event_job
    @event = @job.event
    @unit = @event.unit
    @recipient = params[:recipient]
    @member = @signup.unit_membership
    @user = @member.user
    @card = MailEventCard.new(@event, @member, tally: false)

    mail(to: @user.email, from: unit_from_address_with_name, reply_to: @event.email,
      subject: t(".subject", unit: @unit.name, job: @job.name, event: @event.title))
  end
end
