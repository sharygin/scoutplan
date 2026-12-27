# Tells a member who was confirmed for one or more of an event's jobs that they no longer are (#29).
# Holds the names of the jobs, as the member's place on them may be gone by the time it is sent.
class EventJobReleaseNotifier < ScoutplanNotifier
  deliver_by :email do |config|
    config.mailer = "EventJobMailer"
    config.method = :release_email
    config.if = :email?
  end

  required_param :event
  required_param :job_names
end
