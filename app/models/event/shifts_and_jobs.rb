# The time slots people going pick from (#69), the jobs an event needs filled (#4), and which time
# slot each job is for (#101).
#
# The event form sends both at once, so a job may be for a time slot that isn't saved yet. Each time
# slot has a key, its id or one the form made up, and each job says the key of its own.
module Event::ShiftsAndJobs
  extend ActiveSupport::Concern

  included do
    has_many :event_shifts, -> { order(:id) }, inverse_of: :event, dependent: :destroy
    has_many :event_jobs, inverse_of: :event, dependent: :destroy

    alias_method :shifts, :event_shifts
    alias_method :jobs, :event_jobs

    before_validation :match_jobs_to_shifts
    before_save :free_jobs_from_shifts

    # The order matters: time slots are saved, then jobs are given their ids, then jobs are saved
    accepts_nested_attributes_for :event_shifts, allow_destroy: true
    after_create :give_jobs_their_shifts
    after_update :give_jobs_their_shifts
    accepts_nested_attributes_for :event_jobs, allow_destroy: true
  end

  def shifts?
    event_shifts.count.positive?
  end

  def jobs?
    event_jobs.any?
  end

  # What one of the options is called in a sentence: "time slot", unless they were given a name that
  # has a singular, such as "Shifts"
  def shift_noun
    singular = shift_name.to_s.singularize
    (singular != shift_name && shift_name.split.size <= 2) ? singular.downcase : I18n.t("event_shifts.noun")
  end

  # Jobs still short of confirmed people, with their signups loaded (#4).
  def unfilled_jobs
    event_jobs.includes(:signups, :event_shift).reject(&:filled?)
  end

  # For the "Jobs not filled" line in the digest and reminders (#66): "2 drivers (1 volunteered)
  # and 1 cashier (Morning)", or nil when there are no jobs or every one is filled.
  def unfilled_jobs_summary
    jobs = unfilled_jobs
    return if jobs.empty?

    jobs.map do |job|
      volunteers = I18n.t("event_jobs.show.volunteered_count", count: job.volunteered_count) if job.volunteered_count.positive?
      job.remaining_phrase(note: volunteers)
    end.to_sentence
  end

  private

  def remaining_shifts
    event_shifts.reject(&:marked_for_destruction?)
  end

  # Only those the form sent, rather than loading them all on every save
  def jobs_in_hand
    association(:event_jobs).target
  end

  # A job for a time slot that is being removed goes with it, unless it was the last one: then the
  # event has no time slots any more, and the job is for the whole event.
  def match_jobs_to_shifts
    jobs_in_hand.select(&:shift_key).each do |job|
      shift = remaining_shifts.find { |candidate| candidate.key == job.shift_key }
      next job.mark_for_destruction if shift.nil? && job.shift_key.present? && remaining_shifts.any?

      job.event_shift = shift
    end
  end

  # Removing a time slot removes the jobs it has in the database, so those moving off it, all of them
  # when no time slots are left, have to be gone from it first.
  def free_jobs_from_shifts
    return if association(:event_shifts).target.none?(&:marked_for_destruction?)

    moving = remaining_shifts.any? ? jobs_in_hand.select(&:event_shift_id_changed?).filter_map(&:id) : EventJob.where(event_id: id).ids
    EventJob.where(id: moving).update_all(event_shift_id: nil)
  end

  def give_jobs_their_shifts
    jobs_in_hand.each do |job|
      job.event_shift_id = job.event_shift.id if job.association(:event_shift).loaded? && job.event_shift&.persisted?
    end
  end
end
