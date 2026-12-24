# frozen_string_literal: true

require "rails_helper"

# Messages at the bottom left of the page fade out and go away (#36)
describe "toast messages", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }

  def toast
    post unit_member_test_communications_path(admin.unit, admin, message_type: "digest")
    follow_redirect!
    Nokogiri::HTML(response.body).at_css("[data-controller=toast]")
  end

  it "takes itself off the page, and is a new one each time" do
    login_as(admin.user, scope: :user)
    first = toast
    second = toast

    expect(first["data-action"]).to eq("animationend->toast#dismiss")
    expect(second.text).to eq(first.text)
    expect(second["id"]).not_to eq(first["id"])
  end

  it "stays faded out" do
    css = Rails.root.join("app/assets/tailwind/application.css").read
    expect(css).to match(/--animate-fade-out-after-load: .* forwards;/)
  end
end
