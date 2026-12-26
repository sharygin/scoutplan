# frozen_string_literal: true

require "rails_helper"

RSpec.describe "New-unit pages", type: :request do
  it "aren't part of a self-hosted site" do
    get "/new_unit/start"
    expect(response).to have_http_status(:not_found)

    expect {
      post "/new_unit/save_user_info", params: {first_name: "A", last_name: "B"}
      post "/new_unit/save_unit_info", params: {unit_name: "Troop 1", location: "Here"}
    }.not_to change { [User.count, Unit.count] }
    expect(response).to have_http_status(:not_found)
  end
end
