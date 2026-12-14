# frozen_string_literal: true

require "rails_helper"

describe "who may send messages (Unit Settings → Policies)", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:organizer) { FactoryBot.create(:member, unit: unit, role: "event_organizer") }
  let(:adult) { FactoryBot.create(:member, unit: unit) }
  let(:youth) { FactoryBot.create(:member, :youth, unit: unit) }

  def messages_path
    "/u/#{unit.to_param}/messages"
  end

  def allow!(event_organizers: false, members: false, youth: false)
    unit.settings(:permissions).update!(event_organizers_send_messages: event_organizers.to_s,
      members_send_messages: members.to_s, youth_send_messages: youth.to_s)
  end

  def send_message(title: "Hike on Saturday", **attrs)
    post messages_path, params: {message: {title: title, body: "<div>Bring water</div>", **attrs},
                                 commit: "Send Message"}, as: :turbo_stream
  end

  describe "by default" do
    it "keeps messages to admins" do
      [organizer, adult].each do |member|
        login_as(member.user, scope: :user)
        expect { send_message }.not_to change(Message, :count)
      end
    end
  end

  describe "with event organizers allowed" do
    before { allow!(event_organizers: true) }

    it "lets an event organizer send a message of their own" do
      login_as(organizer.user, scope: :user)

      send_message

      message = Message.last
      expect(message.author).to eq(organizer)
      expect(message).to be_outbox
    end

    it "still refuses a plain adult member" do
      login_as(adult.user, scope: :user)

      expect { send_message }.not_to change(Message, :count)
    end

    it "does not let an organizer write as someone else" do
      login_as(organizer.user, scope: :user)

      send_message(author_id: admin.id)

      expect(Message.last.author).to eq(organizer)
    end

    it "lists only the organizer's own messages" do
      FactoryBot.create(:message, :draft_message, author: admin, sender: admin, title: "Committee agenda")
      FactoryBot.create(:message, :draft_message, author: organizer, sender: organizer, title: "Gear check")
      login_as(organizer.user, scope: :user)

      get messages_path

      expect(response.body).to include("Gear check")
      expect(response.body).not_to include("Committee agenda")
    end

    it "does not open an admin's message for the organizer" do
      theirs = FactoryBot.create(:message, :draft_message, author: admin, sender: admin, title: "Committee agenda")
      login_as(organizer.user, scope: :user)

      get "#{messages_path}/#{theirs.id}/edit"

      expect(response).to redirect_to("/")
    end

    it "lets the organizer delete their own draft" do
      own = FactoryBot.create(:message, :draft_message, author: organizer, sender: organizer)
      login_as(organizer.user, scope: :user)

      delete "#{messages_path}/#{own.id}", as: :turbo_stream

      expect(Message.exists?(own.id)).to be(false)
    end
  end

  describe "with adult members allowed" do
    before { allow!(members: true) }

    it "lets an adult member and an event organizer send" do
      [adult, organizer].each do |member|
        login_as(member.user, scope: :user)
        expect { send_message }.to change(Message, :count).by(1)
      end
    end

    it "doesn't extend to youth members" do
      login_as(youth.user, scope: :user)

      expect { send_message }.not_to change(Message, :count)
    end
  end

  describe "with youth members allowed" do
    before { allow!(youth: true) }

    it "lets a youth member send, copying their parents" do
      parent = FactoryBot.create(:member, unit: unit)
      MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: youth)
      login_as(youth.user, scope: :user)

      send_message(message_recipients_keys: [adult.id])

      message = Message.last
      expect(message.author).to eq(youth)
      expect(message.message_recipients.pluck(:unit_membership_id)).to contain_exactly(adult.id, parent.id)
    end

    it "doesn't extend to adult members" do
      login_as(adult.user, scope: :user)

      expect { send_message }.not_to change(Message, :count)
    end
  end

  describe "youth protection" do
    it "copies a youth recipient's parents even when they were left off the list" do
      parent = FactoryBot.create(:member, unit: unit)
      MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: youth)
      login_as(admin.user, scope: :user)

      send_message(message_recipients_keys: [youth.id])

      expect(Message.last.message_recipients.pluck(:unit_membership_id)).to contain_exactly(youth.id, parent.id)
    end
  end

  describe "the Policies settings page" do
    it "saves both switches for an admin" do
      login_as(admin.user, scope: :user)

      patch "/u/#{unit.to_param}",
        params: {settings: {permissions: {event_organizers_send_messages: "true", members_send_messages: "false",
                                          youth_send_messages: "true"}}}

      unit.reload
      expect(unit.event_organizers_send_messages?).to be(true)
      expect(unit.members_send_messages?).to be(false)
      expect(unit.youth_send_messages?).to be(true)
    end

    it "shows the switches while the messages feature is on" do
      Flipper.enable(:messages)
      login_as(admin.user, scope: :user)

      get "/u/#{unit.to_param}/settings/policies"

      expect(response.body).to include("Event organizers can send messages")
      expect(response.body).to include("Adult members can send messages")
      expect(response.body).to include("Youth members can send messages")
    ensure
      Flipper.disable(:messages)
    end

    it "hides them while the messages feature is off" do
      Flipper.disable(:messages)
      login_as(admin.user, scope: :user)

      get "/u/#{unit.to_param}/settings/policies"

      expect(response.body).to include("Public Calendar Access")
      expect(response.body).not_to include("Event organizers can send messages")
    end
  end
end
