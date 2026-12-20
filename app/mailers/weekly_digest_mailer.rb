# frozen_string_literal: true

class WeeklyDigestMailer < ApplicationMailer
  layout "even_more_basic_mailer"

  before_action :setup

  helper ApplicationHelper

  attr_reader :unit

  def weekly_digest_notification
    Rails.logger.warn("WeeklyDigestMailer#weekly_digest_notification to: #{to_address} from: #{from_address}")
    mail(to: to_address, from: from_address, subject: subject)
  end

  private

  def setup
    @recipient = params[:recipient]
    @unit = params[:unit]
    # Show event times in the unit's zone, not ApplicationMailer's Eastern default
    Time.zone = unit.time_zone
    @upcoming_events = unit.digest_events
    @rsvp_event_ids = @recipient.is_a?(UnitMembership) ? unit.digest_rsvp_event_ids_for(@recipient) : Set.new
    @organized_event_ids = @recipient.is_a?(UnitMembership) ? @recipient.event_organizers.pluck(:event_id).to_set : Set.new
    @digest_note_html = params[:digest_note_html]
    @digest_note_draft = params[:digest_note_draft]
  end

  def subject
    "[#{unit.name}] Weekly Digest"
  end

  def from_address
    email_address_with_name(unit.from_address, unit.name)
  end

  def to_address
    email_address_with_name(@recipient.email, @recipient.display_name)
  end
end
