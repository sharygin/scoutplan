# frozen_string_literal: true

class UnitMembershipProfilePolicy < ApplicationPolicy
  attr_reader :user, :profile

  def initialize(user, profile)
    super
    @user = user
    @profile = profile
  end

  ### Controller actions
  # personal info, contact details and the like: adults for themselves, parents for their children
  def alerts?
    edit?
  end

  def edit?
    return true if profile.member.user == user && profile.member.adult?
    return true if profile.member.child_of?(user)

    false
  end

  def index?
    edit? || own?
  end

  # youth may also open their own display and password pages
  def display?
    edit? || own?
  end

  def security?
    edit? || own?
  end

  # which attributes are saved still depends on edit?; see ProfilesController#profile_params
  def update?
    edit? || own?
  end

  private

  def own?
    profile.member.user == user
  end
end
