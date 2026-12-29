# Tells those who had picked one of an event's time slots that it is cancelled, while the rest of the
# event is still on (#101), and what that leaves them with. For youth, their parents too.
class EventShiftCancellationNotifier < ScoutplanNotifier
  deliver_by :email do |config|
    config.mailer = "EventShiftMailer"
    config.method = :cancellation_email
    config.if = :email?
  end

  deliver_by :twilio_messaging do |config|
    config.json = :format_for_twilio
    config.credentials = :twilio_credentials
    config.ignore_failure = true
    config.if = :sms?
  end

  required_param :event, :shifts, :people

  def format_for_twilio(notification)
    recipient = notification.recipient
    wording = EventShiftCancellationWording.new(recipient, **notification.params.to_h.symbolize_keys.slice(:event, :shifts, :people, :note, :by))
    {
      "From" => ENV.fetch("TWILIO_NUMBER"),
      "To" => recipient.phone,
      "Body" => sms_body(recipient: recipient, wording: wording, event: params[:event])
    }
  end
end
