# frozen_string_literal: true

require "rails_helper"

describe "event organizers creating and publishing events", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit, role: "event_organizer") }
  let(:plain_member) { FactoryBot.create(:member, unit: unit) }
  let(:category) { FactoryBot.create(:event_category, unit: unit) }

  def events_path
    "/u/#{unit.to_param}/schedule"
  end

  def create_event(title: "Spring campout", status: "draft")
    post events_path, params: {event: {title: title, event_category_id: category.id, status: status,
                                       all_day: "true", starts_at_date: 10.days.from_now.to_date.to_s,
                                       ends_at_date: 11.days.from_now.to_date.to_s}}
  end

  describe "creating an event" do
    it "lets an event organizer open the form and save a new event" do
      login_as(organizer.user, scope: :user)

      get "#{events_path}/new"
      expect(response).to have_http_status(:ok)

      expect { create_event }.to change { unit.events.count }.by(1)
    end

    it "lets an event organizer publish as they create" do
      login_as(organizer.user, scope: :user)

      create_event(status: "published")

      expect(unit.events.last).to be_published
    end

    it "refuses a plain member" do
      login_as(plain_member.user, scope: :user)

      expect { create_event }.not_to change(Event, :count)
    end
  end

  describe "draft events" do
    # a category without weather keeps the event page off the network
    let!(:draft) do
      FactoryBot.create(:event, :draft, unit: unit, title: "Draft campout",
        event_category: unit.event_categories.find_or_create_by!(name: "Troop Meeting"))
    end

    it "shows an event organizer a draft they aren't named on" do
      login_as(organizer.user, scope: :user)

      get "#{events_path}/#{draft.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Draft campout")
    end

    it "lists drafts for an admin" do
      login_as(admin.user, scope: :user)

      get "#{events_path}/list"

      expect(response.body).to include("Draft campout")
    end

    it "lists drafts for an event organizer" do
      login_as(organizer.user, scope: :user)

      get "#{events_path}/list"

      expect(response.body).to include("Draft campout")
    end

    it "keeps drafts from a plain member" do
      login_as(plain_member.user, scope: :user)

      get "#{events_path}/list"

      expect(response.body).not_to include("Draft campout")
    end
  end

  describe "publishing several events at once (spreadsheet toggle)" do
    let!(:draft) { FactoryBot.create(:event, :draft, unit: unit) }

    def batch_publish
      post "#{events_path}/batch_updates", params: {event_ids: draft.id.to_s, event: {status: "published"}},
        as: :turbo_stream
    end

    it "works for an event organizer" do
      login_as(organizer.user, scope: :user)

      batch_publish

      expect(draft.reload).to be_published
    end

    it "refuses a plain member" do
      login_as(plain_member.user, scope: :user)

      batch_publish

      expect(draft.reload).to be_draft
    end
  end

  describe "deleting an event" do
    let!(:event) { FactoryBot.create(:event, :published, unit: unit) }

    it "stays with admins" do
      login_as(organizer.user, scope: :user)

      delete "#{events_path}/#{event.id}"

      expect(Event.exists?(event.id)).to be(true)
    end
  end
end
