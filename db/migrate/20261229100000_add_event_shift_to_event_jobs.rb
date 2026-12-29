# frozen_string_literal: true

# A job can be for one of an event's time slots; without one it is for the whole event (#101)
class AddEventShiftToEventJobs < ActiveRecord::Migration[8.0]
  def change
    add_reference :event_jobs, :event_shift
  end
end
