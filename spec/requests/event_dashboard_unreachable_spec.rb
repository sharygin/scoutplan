require "rails_helper"

RSpec.describe "People who can't be reached, on the event dashboard (#40)", type: :request do
  let(:organizer) { FactoryBot.create(:member, :admin) }
  let(:unit) { organizer.unit }
  let(:event) { FactoryBot.create(:event, :published, :requires_rsvp, unit: unit) }
  let!(:lost) { FactoryBot.create(:member, unit: unit).tap { |member| member.user.update!(email: nil, phone: nil) } }
  let!(:friend) { FactoryBot.create(:member, unit: unit, status: :registered) }

  def dashboard
    login_as organizer.user, scope: :user
    get dashboard_unit_event_path(unit, event)
    Nokogiri::HTML(response.body)
  end

  def ids(page, list)
    page.css("##{list} .member-item").map { |item| item["data-member-id"].to_i }
  end

  def pending_counts
    fresh = Event.find(event.id)
    [EventDashboard.new(fresh), EventRsvpTally.new(unit, [fresh]).for(fresh)].map(&:non_respondent_count)
  end

  it "lists them first under Not asked, with a reason, and leaves them out of Pending" do
    page = dashboard
    expect(page.at_css("#members_registered_column h2").text).to eq("Not asked")
    expect(page.css("nav label").map { |label| page.at_css("##{label["for"]}")&.[]("aria-label") }).to eq(["Going", "Declined", "Pending", "Not asked"])
    expect(ids(page, "members_registered")).to eq([lost.id, friend.id])
    expect(ids(page, "members_active")).to eq([organizer.id])
    expect(page.at_css("#unit_membership_#{lost.id} a")["title"]).to eq("Can't be reached: no email address or phone number")
    expect(page.css(".unreachable-icon").size).to eq(1)
    expect(pending_counts).to eq([1, 1])
  end

  it "keeps the icon once they've answered, and says when they did" do
    event.rsvps.create!(unit_membership: lost, respondent: organizer, response: :accepted)
    page = dashboard
    item = page.at_css("#rsvps_accepted .member-item")
    expect(item.at_css(".unreachable-icon")).to be_present
    expect(item.at_css("a")["title"]).to match(/\ACan't be reached: no email address or phone number\nResponded .+ ago\z/)
    expect(pending_counts).to eq([1, 1])
  end

  it "works the same for a group's event" do
    lost.update!(tag_list: ["Hawk Patrol"])
    event.update!(tag_list: ["Hawk Patrol"])
    page = dashboard
    expect(ids(page, "members_active")).to be_empty
    expect(ids(page, "members_registered").first).to eq(lost.id)
    expect(ids(page, "members_registered")).to contain_exactly(lost.id, friend.id, organizer.id)
    expect(pending_counts).to eq([0, 0])
  end
end
