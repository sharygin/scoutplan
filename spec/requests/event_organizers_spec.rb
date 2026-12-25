# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Choosing organizers on the event form", type: :request do
  let(:admin) { FactoryBot.create(:member, :admin) }
  let(:unit) { admin.unit }
  let(:organizer) { FactoryBot.create(:member, unit: unit) }
  let!(:other) { FactoryBot.create(:member, unit: unit) }
  let(:event) { FactoryBot.create(:event, :published, unit: unit) }

  before { event.event_organizers.create!(unit_membership: organizer, assigned_by: admin) }

  # what the browser would send with the form as it loads
  def loaded_ids
    login_as(admin.user, scope: :user)
    get edit_unit_event_path(unit, event)
    Nokogiri::HTML(response.body).css("#organizers_popup input[name='event[event_organizer_unit_membership_ids][]']")
      .select { |input| input["type"] == "hidden" || input["checked"] }.map { |input| input["value"] }
  end

  def save(attributes)
    login_as(admin.user, scope: :user)
    patch unit_event_path(unit, event), params: {event: {title: event.title, **attributes}}
    Event.find(event.id).event_organizers.map(&:unit_membership)
  end

  it "keeps the organizers there are when adding another" do
    ids = loaded_ids + [other.id.to_s]
    expect(save(event_organizer_unit_membership_ids: ids)).to contain_exactly(organizer, other)
  end

  it "removes the last organizer" do
    ids = loaded_ids - [organizer.id.to_s]
    expect(save(event_organizer_unit_membership_ids: ids)).to be_empty
  end

  it "leaves organizers alone when the form doesn't send them" do
    expect(save({})).to eq([organizer])
  end
end
