# frozen_string_literal: true

require "rails_helper"

describe "event_tags", type: :feature do
  before do
    @member = FactoryBot.create(:member)
    @unit = @member.unit
    @event = FactoryBot.create(:event, :published, unit: @unit, title: "Untagged Test Event")
    login_as(@member.user, scope: :user)
  end

  it "shows the untagged event" do
    visit list_unit_events_path(@unit)
    expect(page).to have_content(@event.title)
  end

  it "shows a tagged event to members without the tag" do
    @event.tag_list.add("tag1")
    @event.save!
    @event.reload
    visit list_unit_events_path(@unit)
    expect(page).to have_content(@event.title)
  end

  it "reminds only members with the tag" do
    @event.update!(tag_list: ["tag1"], requires_rsvp: false)
    @member.update!(status: "active")
    expect(@event.notification_recipients).to be_empty
    @member.update!(tag_list: ["tag1"])
    expect(Event.find(@event.id).notification_recipients).to eq([@member])
  end
end
