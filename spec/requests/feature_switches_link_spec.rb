# frozen_string_literal: true

require "rails_helper"

# Site administrators (SCOUTPLAN_ADMINS) get a link to Flipper in Unit Settings (#45)
describe "the feature switches link", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }

  before { login_as(admin.user, scope: :user) }

  def settings_page
    get unit_settings_path(admin.unit)
    response.body
  end

  it "is there for a site administrator" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("SCOUTPLAN_ADMINS").and_return("someone@example.com,#{admin.user.email}")
    expect(settings_page).to include("feature_switches_link", "/flipper")
  end

  it "isn't there for other unit admins" do
    expect(settings_page).not_to include("/flipper")
  end
end
