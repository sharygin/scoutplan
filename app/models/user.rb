class User < ApplicationRecord
  include Flipper::Identifier
  include Contactable

  devise :database_authenticatable, :recoverable, :rememberable, :validatable,
         :omniauthable, omniauth_providers: [:google_oauth2]

  phony_normalize :phone, default_country_code: "US"

  has_many  :unit_memberships, dependent: :destroy
  has_many  :units, through: :unit_memberships
  has_many  :events, through: :units
  # Family links belong to memberships (UnitMembership#parent_relationships and
  # #child_relationships), which clean them up when a membership goes.

  before_validation :check_email
  before_validation :check_password

  # a cleared field means "use the first name", so store nothing rather than ""
  normalizes :nickname, with: ->(nickname) { nickname.strip.presence }

  validates_presence_of :first_name, :last_name

  # stray spaces pasted in with an ID are dropped, and a cleared field stores nothing
  normalizes :bsa_member_id, with: ->(id) { id.strip.presence }

  self.inheritance_column = nil

  has_settings do |s|
    s.key :locale, defaults: { time_zone: "Eastern Time (US & Canada)" }
    s.key :communication, defaults: { intro_sms_sent: false }
  end

  def contactable_object
    self
  end

  def self.from_omniauth(auth)
    with_email(auth.info.email)
  end

  # Addresses are stored in lower case without spaces, so look them up like that, as Devise does
  def self.with_email(email)
    find_for_database_authentication(email: email)
  end

  def family
    unit_memberships.map(&:family).flatten.uniq
  end

  def full_name
    "#{first_name} #{last_name}"
  end

  def display_first_name(user = nil)
    return "You" if user == self

    # nickname.blank? ? first_name : nickname
    nickname.presence || first_name
  end

  def display_name
    full_display_name
  end

  def full_display_name
    "#{display_first_name} #{last_name}"
  end

  def display_email
    anonymous_email? ? "" : email
  end

  def short_display_name(period: true)
    "#{display_first_name} #{last_name&.first}#{period ? '.' : ''}"
  end

  def multiple_units?
    units.count > 1
  end

  def smsable?
    phone.present?
  end

  def check_email
    return if email.present?

    self.email = User.generate_anonymous_email
  end

  def self.generate_anonymous_email
    "anonymous-member-#{SecureRandom.hex(6)}@scoutplan.org"
  end

  def check_password
    return if encrypted_password.present?

    generated_password = Devise.friendly_token.first(8)
    self.password = generated_password
    self.password_confirmation = generated_password
  end

  def disable_delivery!(method: nil)
    unit_memberships.each { |member| member.disable_delivery!(method: method) }
  end

  def password_set?
    password_changed_at.present?
  end

  def super_admin?
    (ENV["SCOUTPLAN_ADMINS"]&.split(",") || ["admin@scoutplan.org"]).include?(email)
  end

  def email_address_with_name
    ActionMailer::Base.email_address_with_name(email, display_name)
  end
end
