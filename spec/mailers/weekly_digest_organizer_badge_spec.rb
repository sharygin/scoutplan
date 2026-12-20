# frozen_string_literal: true

require "rails_helper"

# The weekly digest marks the events the recipient organizes (#68)
RSpec.describe WeeklyDigestMailer, type: :mailer do
  let(:unit) { FactoryBot.create(:unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit) }
  let(:reader) { FactoryBot.create(:member, unit: unit) }
  let!(:campout) do
    FactoryBot.create(:event, :published, unit: unit, title: "Spring Campout",
      starts_at: 3.days.from_now, ends_at: 4.days.from_now)
  end
  let!(:meeting) do
    FactoryBot.create(:event, :published, unit: unit, title: "Troop Meeting",
      starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour)
  end

  before { campout.event_organizers.create!(unit_membership: organizer) }

  def mail_for(member)
    described_class.with(recipient: member, unit: unit).weekly_digest_notification
  end

  # The title line of +title+'s card
  def title_line(mail, title)
    Nokogiri::HTML(mail.html_part.body.decoded).css("div").find { |div| div.css("div").empty? && div.text.strip.start_with?(title) }
  end

  it "marks the organizer's own events, as text" do
    mail = mail_for(organizer)

    expect(title_line(mail, "Spring Campout").text).to include("Organizer")
    expect(title_line(mail, "Troop Meeting").text).not_to include("Organizer")
    expect(mail.attachments).to be_empty
  end

  it "marks them in the plain-text part" do
    text = mail_for(organizer).text_part.body.decoded

    expect(text).to include("* Spring Campout (you're organizing), ")
    expect(text).not_to include("Troop Meeting (you're organizing)")
  end

  it "marks nothing for a member who organizes nothing" do
    mail = mail_for(reader)

    expect(title_line(mail, "Spring Campout").text).not_to include("Organizer")
    expect(mail.text_part.body.decoded).not_to include("you're organizing")
  end
end
