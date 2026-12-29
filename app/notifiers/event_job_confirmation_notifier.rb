# Tells a member an organizer has put them on one or more of an event's jobs (#4), whether by
# confirming their offer or by assigning them, and which they are no longer on, if any (#101).
class EventJobConfirmationNotifier < ScoutplanNotifier
  deliver_by :email do |config|
    config.mailer = "EventJobMailer"
    config.method = :confirmation_email
    config.if = :email?
  end

  required_param :event
  required_param :job_names
end
