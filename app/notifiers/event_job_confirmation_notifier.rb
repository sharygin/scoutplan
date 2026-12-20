# Tells a member an organizer has put them on one of an event's jobs (#4), whether by
# confirming their offer or by assigning them.
class EventJobConfirmationNotifier < ScoutplanNotifier
  deliver_by :email do |config|
    config.mailer = "EventJobMailer"
    config.method = :confirmation_email
    config.if = :email?
  end

  required_param :event_job_signup

  def unit
    @unit ||= params[:event_job_signup]&.event_job&.event&.unit
  end
end
