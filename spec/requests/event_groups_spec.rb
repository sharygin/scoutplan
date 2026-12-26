# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Events for a group", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:hawk) { FactoryBot.create(:member, unit: unit, tag_list: ["Hawk Patrol"]) }
  let(:other) { FactoryBot.create(:member, unit: unit) }
  let(:event) { event_for("Hawk Patrol") }

  def event_for(*tags)
    FactoryBot.create(:event, :published, unit: unit, title: "Campout", requires_rsvp: true, tag_list: tags,
      rsvp_closes_at: 7.days.from_now, starts_at: 10.days.from_now, ends_at: 11.days.from_now)
  end

  def page_for(member, path, **options)
    login_as(member.user, scope: :user)
    get path, **options
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body)
  end

  def summary(member, params, path: audience_unit_events_path(unit))
    page_for(member, path, params: params).text.squish
  end

  before { [admin, hawk, other, event] }

  it "shows the group on the Schedule, and asks only those in it" do
    card = "#event_#{event.id}"
    asked = page_for(hawk, list_unit_events_path(unit)).at_css(card)
    expect(asked.text).to include("Hawk Patrol", "RSVP needed")
    outside = page_for(other, list_unit_events_path(unit)).at_css(card)
    expect(outside.text).to include("Hawk Patrol", "Your family isn't in this group.", "RSVP anyway")
    expect(outside.text).not_to include("RSVP needed")
  end

  it "shows the group on the event page, and says when a response isn't needed" do
    expect(page_for(hawk, unit_event_path(unit, event)).at_css("#rsvp_section").text).to include("Respond Now")
    page = page_for(other, unit_event_path(unit, event))
    expect(page.at_css(".group-badge").text).to include("Hawk Patrol")
    expect(page.at_css("#rsvp_section").text).to include("you don't need to respond", "RSVP anyway")
  end

  it "keeps it off My RSVPs for others, until they answer" do
    expect(page_for(hawk, unit_my_rsvps_path(unit)).text).to include("Campout")
    expect(page_for(other, unit_my_rsvps_path(unit)).text).not_to include("Campout")
    FactoryBot.create(:event_rsvp, event: event, unit_membership: other, respondent: other, response: "accepted")
    expect(page_for(other, unit_my_rsvps_path(unit)).text).to include("Campout")
  end

  it "lets someone outside the group answer" do
    page = page_for(other, new_unit_event_family_rsvp_path(unit, event))
    expect(page.text).to include("(optional)")
    expect(page.at_css(".who-is-asked").text).to include("Your family isn't in this group, so you don't need to respond.")
    expect(page.at_css("#accept")["value"]).to eq("Send Your RSVP")
    login_as(other.user, scope: :user)
    post unit_event_family_rsvps_path(unit, event, unit_membership_id: other.id),
      params: {unit_memberships: {other.id => {response: "accepted"}}}, as: :turbo_stream
    expect(event.rsvps.reload.map(&:unit_membership)).to eq([other])
  end

  it "says on the RSVP form who in the family is asked" do
    note = -> { page_for(other, new_unit_event_family_rsvp_path(unit, event)).at_css(".who-is-asked")&.text&.squish }
    child = FactoryBot.create(:member, :youth, unit: unit, tag_list: ["Hawk Patrol"])
    child.user.update!(first_name: "Riley", nickname: nil)
    MemberRelationship.create!(parent_unit_membership: other, child_unit_membership: child)
    expect(note.call).to eq("Response requested for Riley, optional for others.")
    child.update!(tag_list: [])
    UnitMembership.find(other.id).update!(tag_list: ["Hawk Patrol"])
    expect(note.call).to eq("Response requested for you, optional for others.")
    child.update!(tag_list: ["Hawk Patrol"])
    expect(note.call).to be_nil
  end

  it "looks up each group once however many events a page has" do
    count = lambda do
      queries = 0
      counter = ->(*, payload) { queries += 1 if payload[:sql].match?(/member_taggings|"unit_tags"/) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { page_for(admin, list_unit_events_path(unit)) }
      queries
    end
    count.call
    once = count.call
    4.times { event_for("Hawk Patrol") }
    expect(count.call).to eq(once)
  end

  it "lists others on the dashboard as not asked" do
    page = page_for(admin, dashboard_unit_event_path(unit, event))
    expect(page.at_css("#members_active").text).to include(hawk.last_name)
    expect(page.at_css("#members_registered_column").text).to include("Not asked", other.last_name)
  end

  describe "the event form" do
    it "says who would be asked" do
      expect(summary(admin, {tags: ["Hawk Patrol"], requires_rsvp: "true"})).to include("Asks 1 adult to RSVP.", hawk.last_name)
      expect(summary(admin, {tags: ["Hawk Patrol"], requires_rsvp: "false"})).to include("For 1 adult.")
      expect(summary(admin, {tags: ["New"], requires_rsvp: "true"})).to include("Nobody has this tag, so nobody will be asked")
      expect(summary(admin, {requires_rsvp: "true"})).to eq("")
      expect(Event.find(event.id).tag_list).to eq(["Hawk Patrol"])
    end

    it "says so only to those who can edit the event" do
      event.event_organizers.create!(unit_membership: hawk, assigned_by: admin)
      expect(summary(hawk, {tags: ["Hawk Patrol"]}, path: unit_event_audience_path(unit, event))).to include("1 adult")
      [audience_unit_events_path(unit), unit_event_audience_path(unit, event)].each do |path|
        login_as(other.user, scope: :user)
        get path, params: {tags: ["Hawk Patrol"]}
        expect(response.body).not_to include("See who")
      end
    end

    it "offers the groups people are in, but not tags that only label documents" do
      Document.new(documentable: unit).tap { |document| document.document_tag_list.add("Knots") }.save!
      page = page_for(admin, edit_unit_event_path(unit, event))
      expect(page.at_css("#tags_popup").text).to include("Hawk Patrol")
      expect(page.at_css("#tags_popup").text).not_to include("Knots")
      expect(page.at_css("#event_audience").text).to include("Asks", "1 adult")
    end

    it "keeps the audience when a change says nothing about it" do
      login_as(admin.user, scope: :user)
      patch unit_event_path(unit, event), params: {event: {title: "Hike"}}
      expect(Event.find(event.id)).to have_attributes(title: "Hike", tag_list: ["Hawk Patrol"])
    end
  end

  it "leaves tagging people to admins" do
    login_as(other.user, scope: :user)
    patch unit_unit_membership_path(unit, other), params: {unit_membership: {tag_list: ["Hawk Patrol"]}}
    expect(UnitMembership.find(other.id).tag_list).to be_empty
  end
end
