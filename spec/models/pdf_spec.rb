# frozen_string_literal: true

require "rails_helper"

# Titles go beyond what Prawn's built-in font can draw, which used to be a 500 (#59)
RSpec.describe "PDFs" do
  let(:unit) { create(:unit, name: "Troop 69 🦅") }
  let(:event) do
    create(:event, :published, :requires_rsvp, unit: unit, title: "Campout 🏕️ → Łódź 日本",
      description: "Bring snacks 🔥", starts_at: 10.days.from_now, ends_at: 11.days.from_now)
  end

  it "prints upcoming events" do
    expect(Pdf::FridgeCalendar.new(unit, [event]).render).to start_with("%PDF")
  end

  it "prints an event's brief" do
    expect(Pdf::EventBrief.new(event).render).to start_with("%PDF")
  end

  it "prints an event's roster" do
    member = create(:unit_membership, unit: unit)
    event.rsvps.create!(unit_membership: member, respondent: member, response: :accepted)

    pdf = Pdf::EventRoster.new(event)

    # rows too short for the text would push it onto pages of its own
    expect(pdf.page_count).to eq(1)
    expect(pdf.render).to start_with("%PDF")
  end

  it "draws emoji and leaves out what it can't draw" do
    pdf = Pdf::Base.new
    text = ->(string) { pdf.send(:printable, [{text: string}]).first[:text] }

    expect(text.call("Campout 🏕️ → Łódź\n✓ 👨‍👩‍👧 🇺🇸")).to eq("Campout 🏕️ → Łódź\n✓ 👨‍👩‍👧 🇺🇸")
    expect(text.call("Night 日本 hike")).to eq("Night  hike")
    expect { pdf.text("Campout 🏕️") }.to change { pdf.state.page.xobjects.size }.by(1)
  end
end
