class EventJobMailer < ScoutplanMailer
  layout "basic_mailer"

  # To someone confirmed for one or more jobs, who may be off others
  def confirmation_email
    job_mail(confirmed: params[:job_names], released: params[:released] || [], by: params[:confirmed_by])
  end

  # To someone who was confirmed for a job and no longer is (#29)
  def release_email
    job_mail(released: params[:released])
  end

  private

  def job_mail(released:, **changes)
    @event = params[:event]
    @unit = @event.unit
    @recipient = @member = params[:recipient]
    @wording = EventJobWording.new(@event, @member, released: released, **changes)
    @card = MailEventCard.new(@event, @member, released: released.map { |job| job.with_indifferent_access[:label] })

    mail(to: @member.email, from: unit_from_address_with_name, reply_to: @event.email,
      subject: @wording.subject, template_name: "job_mail")
  end
end
