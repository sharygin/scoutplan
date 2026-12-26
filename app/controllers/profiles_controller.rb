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
    @youth = own_youth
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
      if policy(@profile).edit?
        update_settings
        update_youth_rsvps
      end
      redirect_to root_path, notice: "Member settings have been updated"
    else
      # update! raised here, so a bad value (a blank name, a mistyped BSA ID)
      # was a server error rather than the form again with what to fix
      @youth = own_youth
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
      :ical_suppress_declined,
      :roster_display_email, :roster_display_phone,
      user_attributes: [:id, :first_name, :last_name, :nickname, :bsa_member_id, :email, :phone, :password, :password_confirmation, :first_day_of_week]
    )
  end

  # the signed-in parent's own children, and only on the parent's own profile
  def own_youth
    return [] unless @member.user == current_user

    @member.children.includes(:user).select { |child| child.youth? && !child.status_inactive? }
           .sort_by(&:display_first_name)
  end

  # youth_rsvps: { child's membership id => "true" or "false" }
  def update_youth_rsvps
    return unless params[:youth_rsvps].present?

    own_youth.each do |child|
      allow = params[:youth_rsvps][child.id.to_s]
      next if allow.nil? || (allow == "true" && !child.contactable_via?(:email))

      child.update!(allow_youth_rsvps: allow)
    end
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
    @member.compute_contactability! # stored, so it has to follow the switches just saved
  end
end
