# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Signing in", type: :request do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  let(:user) { create(:unit_membership).user }

  before { user.update!(email: "jo@example.com", password: "right-password", password_confirmation: "right-password") }

  def submit(email, password = "")
    post user_session_path, params: {user: {email: email, password: password}}
  end

  ["jo@example.com", "Jo@Example.com", " jo@example.com "].each do |email|
    it "takes #{email.inspect} with the password" do
      submit(email, "right-password")
      expect(response).to redirect_to(root_path)
    end

    it "sends a link to #{email.inspect}" do
      expect { submit(email) }.to change(MagicLink, :count).by(1)
      expect(response.body).to include("Check your email")
    end
  end

  it "sends someone already signed in on to the app, from the page and from a form left open" do
    login_as(user, scope: :user)
    get new_user_session_path
    expect(response).to redirect_to(root_path)
    submit("jo@example.com", "right-password")
    expect(response).to redirect_to(root_path)
  end

  it "doesn't mind that the unit last opened in this browser is gone" do
    cookies[:current_unit_id] = "0"
    submit("jo@example.com", "right-password")
    expect(response).to redirect_to(root_path)
  end

  it "has the browser save a new password for the address it goes with" do
    login_as(user, scope: :user)
    member = user.unit_memberships.first
    get security_unit_member_path(member.unit, member)
    expect(Nokogiri::HTML(response.body).at_css("form input[autocomplete=username]")["value"]).to eq("jo@example.com")
  end

  describe "with Google" do
    around do |example|
      OmniAuth.config.test_mode = true
      example.run
      OmniAuth.config.mock_auth.delete(:google_oauth2)
      OmniAuth.config.test_mode = false
    end

    def google_as(email)
      OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "1", info: {email: email})
      get user_google_oauth2_omniauth_callback_path
    end

    it "finds the member however Google writes the address" do
      google_as("Jo@Example.com")
      expect(response).to redirect_to(root_path)
    end

    # Safari before 16.4 doesn't say where a request comes from (Sec-Fetch-Site), so the token in the
    # form is checked instead. The tests otherwise run without this check.
    it "goes to Google from old browsers too, but not from another site's form" do
      OmniAuth.config.test_mode = false
      ActionController::Base.config.allow_forgery_protection = true
      get new_user_session_path
      token = Nokogiri::HTML(response.body).at_css("form[action*=google] input[name=authenticity_token]")["value"]

      post user_google_oauth2_omniauth_authorize_path, params: {authenticity_token: token}
      expect(response.location).to start_with("https://accounts.google.com/")
      post user_google_oauth2_omniauth_authorize_path, params: {authenticity_token: "forged"}
      expect(response).to have_http_status(422)
    ensure
      ActionController::Base.config.allow_forgery_protection = false
    end

    it "turns away an address nobody has" do
      google_as("someone@example.com")
      expect(response).to redirect_to(new_user_session_path)
      expect(flash[:alert]).to include("someone@example.com")
    end
  end
end
