# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Roster details", type: :request do
  include Warden::Test::Helpers

  after { Warden.test_reset! }

  let(:unit) { create(:unit) }
  let(:admin) { create(:unit_membership, :admin, unit: unit) }
  let(:parent) { create(:unit_membership, unit: unit, member_type: "adult") }
  let(:youth) { create(:unit_membership, unit: unit, member_type: "youth") }
  let(:other) { create(:unit_membership, unit: unit, member_type: "adult", tag_list: ["Hawk Patrol"]) }

  before do
    parent.child_relationships.create!(child_unit_membership: youth)
    {parent => "Dana", youth => "Riley", other => "Morgan"}.each do |member, name|
      member.user.update!(first_name: name, last_name: "Abbott", nickname: nil)
    end
    other.user.update!(email: "morgan@example.org", phone: "+15035550142")
  end

  def roster(as:)
    login_as(as.user, scope: :user)
    get unit_members_path(unit)
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body).css("li.member")
  end

  # name => where it leads, or nil
  def links(rows)
    rows.to_h { |row| [row.at_css("h3").text.strip, row.at_css("a")&.[]("href")] }
  end

  it "shows tags, and contact info only when it's shared" do
    row = roster(as: parent).find { |r| r.text.include?("Morgan") }
    expect(row.text).to include("Hawk Patrol")
    expect(response.body).not_to include("morgan@example.org")
    expect(response.body).not_to match(/555.{0,3}0142/)

    other.update!(roster_display_email: true)
    expect(roster(as: parent).text).to include("morgan@example.org")
    expect(response.body).not_to match(/555.{0,3}0142/)

    other.update!(roster_display_email: false, roster_display_phone: true)
    expect(roster(as: parent).text).to include("(503) 555-0142")
    expect(response.body).not_to include("morgan@example.org")
  end

  it "doesn't show a made-up address, or fail without a phone" do
    other.user.update!(email: User.generate_anonymous_email, phone: nil)
    other.update!(roster_display_email: true, roster_display_phone: true)
    expect(roster(as: parent).text).not_to include("anonymous-member")
  end

  it "links parents to their own and their children's profiles only" do
    expect(links(roster(as: parent))).to eq(
      "Dana Abbott" => profile_unit_member_path(unit, parent),
      "Riley Abbott" => profile_unit_member_path(unit, youth),
      "Morgan Abbott" => nil
    )
    [parent, youth].each do |member|
      get profile_unit_member_path(unit, member)
      expect(response).to have_http_status(:ok)
    end
  end

  it "links youth to their own profile only" do
    expect(links(roster(as: youth))).to eq(
      "Dana Abbott" => nil, "Riley Abbott" => profile_unit_member_path(unit, youth), "Morgan Abbott" => nil
    )
    get profile_unit_member_path(unit, youth)
    expect(response).to have_http_status(:ok)
  end

  it "links admins to the member form for everyone" do
    expect(links(roster(as: admin)).values).to match_array(
      [admin, parent, youth, other].map { |member| edit_unit_member_path(unit, member) }
    )
  end

  it "offers Add a Member to admins only" do
    new_member = "a[href='#{new_unit_unit_membership_path(unit)}']"
    roster(as: parent)
    expect(Nokogiri::HTML(response.body).css(new_member)).to be_empty
    roster(as: admin)
    expect(Nokogiri::HTML(response.body).css(new_member)).to be_present
  end
end
