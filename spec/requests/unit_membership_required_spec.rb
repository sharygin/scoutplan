# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Unit pages and membership", type: :request do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  let(:unit) { create(:unit) }
  let(:member) { create(:unit_membership, unit: unit) }
  let(:visitor) { create(:unit_membership, :admin) }

  def expect_refused
    login_as(visitor.user, scope: :user)
    yield
    expect(response).to redirect_to(root_path)
  end

  it "are for the unit's own members, whole or as a Turbo frame" do
    paths = [unit_members_path(unit), list_unit_events_path(unit), new_unit_search_path(unit), unit_wiki_pages_path(unit)]
    paths.each do |path|
      expect_refused { get path }
      expect_refused { get path, headers: {"Turbo-Frame" => "main"} }
    end
    expect_refused { post unit_searches_path(unit), params: {query: member.last_name}, as: :turbo_stream }
  end

  it "open for members" do
    login_as(member.user, scope: :user)
    get unit_members_path(unit), headers: {"Turbo-Frame" => "main"}
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(CGI.escapeHTML(member.full_display_name))
  end

  it "don't turn anyone away from the public event list, or visitors from a public calendar" do
    get public_unit_events_path(unit)
    expect(response).not_to be_redirect
    unit.update!(public_calendar: true)
    get list_unit_events_path(unit)
    expect(response).not_to be_redirect
    login_as(visitor.user, scope: :user)
    get public_unit_events_path(unit)
    expect(response).not_to be_redirect
  end
end
