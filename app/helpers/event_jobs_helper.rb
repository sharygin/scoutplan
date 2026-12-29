module EventJobsHelper
  # The event form's chips (#101): jobs that are alike but for their time slot share one
  def event_job_chips(jobs)
    jobs.each_with_object([]) do |job, chips|
      chip = chips.find { |others| others.none? { |other| other.overlaps?(job) } && alike_jobs?(others.first, job) }
      chip ? chip << job : chips << [job]
    end
  end

  # Who would be told if this job were removed: those confirmed for it, unless the event is a draft or
  # has started
  def told_of_removal(job)
    return [] unless job.persisted? && job.event.published? && !job.event.started?

    job.confirmed_signups.map(&:unit_membership).select { |member| EventJobNotice.for?(member, by: current_member) }.map(&:display_name)
  end

  private

  def alike_jobs?(job, other)
    [job.name, job.needed, job.audience] == [other.name, other.needed, other.audience]
  end
end
