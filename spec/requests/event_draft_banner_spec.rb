# frozen_string_literal: true

require "rails_helper"

RSpec.describe "The event page's status banner", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }

  def page_for(status)
    # the weather panel makes a web request; it has nothing to do with the banner
    allow_any_instance_of(EventCategory).to receive(:show_weather?).and_return(false)
    event = FactoryBot.create(:event, status, unit: admin.unit)
    login_as(admin.user, scope: :user)
    get unit_event_path(admin.unit, event)
    Nokogiri::HTML(response.body)
  end

  it "says when the event is a draft" do
    expect(page_for(:draft).text).to include("This event is an unpublished draft.")
  end

  it "says nothing on a published event" do
    html = page_for(:published)
    expect(html.text).not_to include("unpublished draft")
    expect(html.css("nav li").map { |li| li.text.squish }).not_to include("Published")
  end
end
