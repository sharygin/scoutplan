# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Signing in with email after a password was entered", type: :feature, js: true do
  let(:user) { create(:unit_membership).user }

  before do
    visit new_user_session_path
    fill_in "user_email", with: user.email
  end

  it "sends the link after a wrong password was typed" do
    click_link "sign in with a password"
    fill_in "user_password", with: "wrong"
    click_link "sign in with email"
    click_button I18n.t("global.sign_in_with_email")

    expect(page).to have_content("Check your email")
    expect(MagicLink.count).to eq(1)
  end

  it "sends the link when the browser filled in the hidden password box" do
    page.execute_script("document.querySelector('#user_password').value = 'autofilled'")
    click_button I18n.t("global.sign_in_with_email")

    expect(page).to have_content("Check your email")
    expect(MagicLink.count).to eq(1)
  end

  it "keeps the password box after a wrong password, for another try" do
    click_link "sign in with a password"
    fill_in "user_password", with: "wrong"
    click_button I18n.t("global.sign_in_with_password")

    expect(page).to have_content("combination is incorrect")
    expect(page).to have_field("user_email", with: user.email)
    fill_in "user_password", with: "password"
    click_button I18n.t("global.sign_in_with_password")
    expect(page).to have_no_field("user_email")
  end

  it "still signs in with a password" do
    click_link "sign in with a password"
    fill_in "user_password", with: "password"
    click_button I18n.t("global.sign_in_with_password")

    expect(page).to have_no_field("user_password")
    expect(MagicLink.count).to eq(0)
  end
end
