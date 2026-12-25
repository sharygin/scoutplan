# frozen_string_literal: true

class EventReminderMailer < ApplicationMailer
  layout "basic_mailer"

  helper ApplicationHelper

  before_action :setup

  def event_reminder_notification
    mail(to: to_address, from: from_address, subject: subject)
  end

  private

  def setup
    @recipient = params[:recipient]
    @event = params[:event]
    @unit = @event.unit
    @card = MailEventCard.new(@event, @recipient)
  end

  ### mail methods
  def from_address
    email_address_with_name(@unit.from_address, @unit.name)
  end

  def subject
    "[#{@event.unit.name}] #{@event.title} Reminder"
  end

  def to_address
    email_address_with_name(@recipient.email, @recipient.full_display_name)
  end
end
