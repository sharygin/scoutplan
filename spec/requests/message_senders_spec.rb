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

    it "starts a youth's message with their parents as recipients" do
      parent = FactoryBot.create(:member, unit: unit, first_name: "Paloma")
      MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: youth)
      login_as(youth.user, scope: :user)

      get "#{messages_path}/new"

      expect(response.body).to include(%(data-recipient-id="#{parent.id}"))
    end

    it "lets a youth member send when a parent is among the recipients" do
      parent = FactoryBot.create(:member, unit: unit)
      MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: youth)
      login_as(youth.user, scope: :user)

      send_message(message_recipients_keys: [adult.id, parent.id])

      expect(Message.last.author).to eq(youth)
      expect(Message.last).to be_outbox
    end

    it "doesn't extend to adult members" do
      login_as(adult.user, scope: :user)

      expect { send_message }.not_to change(Message, :count)
    end
  end

  describe "youth protection when sending" do
    let(:parent) { FactoryBot.create(:member, unit: unit, first_name: "Paloma") }
    let(:other_adult) { FactoryBot.create(:member, unit: unit) }

    before do
      MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: youth)
      login_as(admin.user, scope: :user)
    end

    it "refuses a message to a youth with no parent and only one active adult (the sender), keeping it as a draft" do
      send_message(message_recipients_keys: [youth.id])

      expect(Message.last).to be_draft
      expect(response.body).to include("Not sent")
    end

    it "doesn't put back a parent whose chip was removed" do
      send_message(message_recipients_keys: [youth.id])

      expect(Message.last.message_recipients.pluck(:unit_membership_id)).to eq([youth.id])
    end

    it "sends when a parent of the youth is among the recipients" do
      send_message(message_recipients_keys: [youth.id, parent.id])

      expect(Message.last).to be_outbox
    end

    it "counts an active adult sender as one of the two adults" do
      send_message(message_recipients_keys: [youth.id, adult.id])

      expect(Message.last).to be_outbox
    end

    it "doesn't count adults who aren't active" do
      registered = FactoryBot.create(:member, :registered, unit: unit)
      send_message(message_recipients_keys: [youth.id, registered.id])

      expect(Message.last).to be_draft
    end

    describe "with a sender who doesn't count as an active adult" do
      let(:sender) { FactoryBot.create(:member, :registered, unit: unit) }
      let(:other_youth) { FactoryBot.create(:member, :youth, unit: unit) }
      let(:other_parent) { FactoryBot.create(:member, unit: unit) }

      before do
        MemberRelationship.create!(parent_unit_membership: other_parent, child_unit_membership: other_youth)
        allow!(members: true)
        login_as(sender.user, scope: :user)
      end

      it "doesn't let one youth's parent cover another youth" do
        send_message(message_recipients_keys: [youth.id, parent.id, other_youth.id])

        expect(Message.last).to be_draft
      end

      it "sends when each youth has their own parent on it" do
        send_message(message_recipients_keys: [youth.id, parent.id, other_youth.id, other_parent.id])

        expect(Message.last).to be_outbox
      end

      it "sends when two active adults are among the recipients" do
        send_message(message_recipients_keys: [youth.id, other_youth.id, adult.id, other_adult.id])

        expect(Message.last).to be_outbox
      end
    end

    it "applies to scheduling too" do
      post messages_path, params: {message: {title: "Later", body: "<div>x</div>", send_at: 2.days.from_now,
                                             message_recipients_keys: [youth.id]},
                                   commit: "Schedule and save"}, as: :turbo_stream

      expect(Message.last).to be_draft
    end

    it "doesn't stop saving a draft" do
      post messages_path, params: {message: {title: "Draft", body: "<div>x</div>", message_recipients_keys: [youth.id]},
                                   commit: "Save Draft"}, as: :turbo_stream

      expect(Message.last.title).to eq("Draft")
    end

    it "applies to a youth author writing to adults" do
      allow!(youth: true)
      login_as(youth.user, scope: :user)

      send_message(message_recipients_keys: [adult.id])

      expect(Message.last).to be_draft
    end
  end

  describe "a parent writing to their own family" do
    let(:parent) { FactoryBot.create(:member, unit: unit) }
    let(:co_parent) { FactoryBot.create(:member, unit: unit, first_name: "Corinne") }

    before do
      MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: youth)
      MemberRelationship.create!(parent_unit_membership: co_parent, child_unit_membership: youth)
      allow!(members: true)
      login_as(parent.user, scope: :user)
    end

    it "may send to their child alone" do
      send_message(message_recipients_keys: [youth.id])

      expect(Message.last).to be_outbox
    end

    it "isn't given the other parent as a chip when picking their child" do
      post "#{messages_path}/recipients/resolve/#{youth.to_gid_param}", as: :turbo_stream

      expect(response.body).to include(%(data-recipient-id="#{youth.id}"))
      expect(response.body).not_to include(%(data-recipient-id="#{co_parent.id}"))
    end

    it "is checked as usual once someone outside the family is included" do
      other_youth = FactoryBot.create(:member, :youth, unit: unit)
      send_message(message_recipients_keys: [youth.id, other_youth.id])

      expect(Message.last).to be_draft
    end
  end

  describe "picking a youth from the address book" do
    it "adds their parents as chips" do
      parent = FactoryBot.create(:member, unit: unit)
      MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: youth)
      login_as(admin.user, scope: :user)

      post "#{messages_path}/recipients/resolve/#{youth.to_gid_param}", as: :turbo_stream

      expect(response.body).to include(%(data-recipient-id="#{parent.id}"))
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
