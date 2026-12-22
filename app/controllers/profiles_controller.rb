# frozen_string_literal: true

class ProfilesController < ApplicationController
  layout "unitless"

  before_action :find_profile

  def index
    authorize @profile
    # relatives whose profiles the viewer may open: a parent's children, but not a youth's parents
    @family = @member.family(include_self: false).select do |relative|
      policy(UnitMembershipProfile.new(relative)).index?
    end
  end

  def edit
    authorize @profile
  end

  def alerts
    authorize @profile
  end

  def security
    authorize @profile
  end

  def display
    authorize @profile
  end

  def update
    authorize @profile
    if @member.update(profile_params)
      update_settings if policy(@profile).edit?
      redirect_to root_path, notice: "Member settings have been updated"
    else
      # update! raised here, so a bad value (a blank name, a mistyped BSA ID)
      # was a server error rather than the form again with what to fix
      render :edit, status: :unprocessable_entity
    end
  end

  def payments
    @user = current_user
    @payments = Payment.where(unit_membership: @user.family.collect(&:id)).order(created_at: :desc)
  end

  def test; end

  def update_password
    authorize @profile
  end

  def perform_password_update
    # the same people who may open the change-password page
    authorize @profile, :security?

    if @member.update(password_params.merge(password_changed_at: Time.now))
      redirect_to root_path, notice: "Password updated"
    else
      render "security"
    end
  end

  private

  def find_profile
    @member = UnitMembership.find(params[:profile_id] || params[:id])
    @unit = @member.unit
    @current_member = @unit.membership_for(current_user)
    @profile = UnitMembershipProfile.new(@member)
  end

  # youth can save what's on their display page; the rest is for their parents
  def profile_params
    policy(@profile).edit? ? member_params : display_params
  end

  def display_params
    params.require(:unit_membership).permit(user_attributes: [:id, :first_day_of_week])
  end

  def password_params
    params.require(:unit_membership).permit(user_attributes: [:id, :password, :password_confirmation])
  end

  def member_params
    params.require(:unit_membership).permit(
      :allow_youth_rsvps,
      :ical_suppress_declined,
      :roster_display_email, :roster_display_phone,
      user_attributes: [:id, :first_name, :last_name, :nickname, :bsa_member_id, :email, :phone, :password, :password_confirmation, :first_day_of_week]
    )
  end

  def setting_params
    params.require(:settings).permit(communication: [:via_email, :via_sms])
  end

  def update_settings
    return unless params[:settings].present?

    setting_params.each do |category, kvpairs|
      kvpairs.transform_keys(&:to_sym)
      @member.settings(category.to_sym).update!(kvpairs)
    end
  end
end
