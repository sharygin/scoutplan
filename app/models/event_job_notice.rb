# Tells a member what an organizer has changed about their jobs on an event, in one email however many
# jobs it is about (#101): those they are now confirmed for, and those they no longer are.
class EventJobNotice
  class << self
    # Whether there is a point in telling them: it is news, and there is a way to
    def for?(member, by:)
      member.user != by&.user && member.contactable_via?(:email)
    end

    # confirmed: EventJobs; released: hashes from .released
    def deliver(event, member, by:, confirmed: [], released: [])
      confirmed = confirmed.map(&:label)
      ActiveRecord.after_all_transactions_commit do
        if confirmed.any?
          EventJobConfirmationNotifier.with(event: event, job_names: confirmed, confirmed_by: by, released: released).deliver_later(member)
        elsif released.any?
          EventJobReleaseNotifier.with(event: event, released: released).deliver_later(member)
        end
      end
    end

    # A job someone is no longer on, as it was: it may be gone by the time the email is written
    def released(job)
      {label: job.label, shift_id: job.event_shift_id, shift: job.event_shift&.name}
    end
  end
end
