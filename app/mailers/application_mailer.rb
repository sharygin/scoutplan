# frozen_string_literal: true

# base Mailer
class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("MAIL_FROM", "info@scoutplan.org")
  layout "mailer"
  before_action :set_time_zone

  helper MagicLinksHelper, MailerStyleHelper, RsvpClosesHelper

  # Dates and times read as they do on the unit's own pages. Mail that isn't about a unit, such as
  # a sign-in link, keeps the default.
  def set_time_zone
    Time.zone = unit_for_time_zone&.time_zone || "Eastern Time (US & Canada)"
  end

  def subject
    return "" unless respond_to?(:unit)

    "[#{unit.name}]"
  end

  private

  # Runs before the mailers' own setup, so it works from what they were given
  def unit_for_time_zone
    given = params || {}
    given[:unit] || given.values_at(:recipient, :member, :event).filter_map { |source| source.try(:unit) }.first
  end
end
