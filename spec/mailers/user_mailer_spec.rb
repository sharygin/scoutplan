require "rails_helper"

RSpec.describe UserMailer, type: :mailer do
  describe "session_email" do
    it "sends" do
      member = create(:member)
      link = MagicLink.generate_link(member, "/", 1.hour)
      mail = UserMailer.with(magic_link: link).session_email
      expect(mail.to).to eq([member.user.email])
      expect(mail.subject).to eq("Your Scoutplan sign-in link")
    end
  end
end
