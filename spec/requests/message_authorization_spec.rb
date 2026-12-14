# frozen_string_literal: true

require "rails_helper"

describe "message authorization", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:plain_member) { FactoryBot.create(:member, unit: unit) }
  let(:message) do
    FactoryBot.create(:message, :draft_message, author: admin, sender: admin, title: "Campout plans")
  end

  let(:other_unit) { FactoryBot.create(:unit) }
  let(:other_admin) { FactoryBot.create(:member, :admin, unit: other_unit) }
  let(:foreign_message) do
    FactoryBot.create(:message, :draft_message, author: other_admin, sender: other_admin, title: "Secret plans")
  end

  def messages_path(as_unit = unit)
    "/u/#{as_unit.to_param}/messages"
  end

  def save_draft_params(**attrs)
    {message: {title: "Hello", body: "<div>Hi</div>", **attrs}, commit: "Save Draft"}
  end

  describe "POST /u/:unit/messages" do
    it "lets an admin create a draft, authored by themselves" do
      login_as(admin.user, scope: :user)

      expect { post messages_path, params: save_draft_params, as: :turbo_stream }
        .to change(Message, :count).by(1)
      expect(Message.last.author).to eq(admin)
    end

    it "refuses a plain member" do
      login_as(plain_member.user, scope: :user)

      expect { post messages_path, params: save_draft_params }.not_to change(Message, :count)
    end

    it "lets an admin write on behalf of another adult in the unit" do
      leader = FactoryBot.create(:member, unit: unit)
      login_as(admin.user, scope: :user)

      post messages_path, params: save_draft_params(author_id: leader.id), as: :turbo_stream

      expect(Message.last.author).to eq(leader)
    end

    it "does not let the author be a member of another unit" do
      login_as(admin.user, scope: :user)

      post messages_path, params: save_draft_params(author_id: other_admin.id), as: :turbo_stream

      expect(Message.last.author).to eq(admin)
    end

    it "drops recipients who belong to another unit" do
      neighbor = FactoryBot.create(:member, unit: unit)
      login_as(admin.user, scope: :user)

      post messages_path,
        params: save_draft_params(message_recipients_keys: [neighbor.id, other_admin.id]), as: :turbo_stream

      expect(Message.last.message_recipients.pluck(:unit_membership_id)).to eq([neighbor.id])
    end

    it "attaches a fresh upload but not a file already attached elsewhere" do
      fresh = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("new"), filename: "new.txt")
      foreign_message.attachments.attach(io: StringIO.new("secret"), filename: "secret.txt")
      taken = foreign_message.attachments.first.blob
      login_as(admin.user, scope: :user)

      post messages_path, params: save_draft_params.merge(blob_ids: [fresh.id, taken.id]), as: :turbo_stream

      expect(Message.last.attachments.map(&:blob_id)).to eq([fresh.id])
    end
  end

  describe "PATCH /u/:unit/messages/:id" do
    it "lets an admin update a message" do
      login_as(admin.user, scope: :user)

      patch "#{messages_path}/#{message.id}", params: save_draft_params(title: "Updated"), as: :turbo_stream

      expect(message.reload.title).to eq("Updated")
    end

    it "refuses a plain member" do
      login_as(plain_member.user, scope: :user)

      patch "#{messages_path}/#{message.id}", params: save_draft_params(title: "Hijacked")

      expect(message.reload.title).to eq("Campout plans")
    end

    it "refuses an admin of another unit" do
      login_as(other_admin.user, scope: :user)

      patch "#{messages_path(other_unit)}/#{message.id}", params: save_draft_params(title: "Hijacked")

      expect(response).to have_http_status(:not_found)
      expect(message.reload.title).to eq("Campout plans")
    end

    it "does not let a non-admin author send the message" do
      author = FactoryBot.create(:member, unit: unit)
      own = FactoryBot.create(:message, :draft_message, author: author, sender: admin)
      login_as(author.user, scope: :user)

      patch "#{messages_path}/#{own.id}",
        params: save_draft_params.merge(commit: "Send Message"), as: :turbo_stream

      expect(own.reload).to be_draft
    end
  end

  describe "GET /u/:unit/messages/:id" do
    it "shows a message to an admin" do
      login_as(admin.user, scope: :user)

      get "#{messages_path}/#{message.id}"

      expect(response.body).to include("Campout plans")
    end

    it "refuses a plain member" do
      login_as(plain_member.user, scope: :user)

      get "#{messages_path}/#{message.id}"

      expect(response.body).not_to include("Campout plans")
    end

    it "does not show another unit's message" do
      login_as(admin.user, scope: :user)

      get "#{messages_path}/#{foreign_message.id}"

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /u/:unit/messages/:id/duplicate" do
    it "refuses a plain member" do
      message
      login_as(plain_member.user, scope: :user)

      expect { post "#{messages_path}/#{message.id}/duplicate" }.not_to change(Message, :count)
    end

    it "does not copy another unit's message" do
      foreign_message
      login_as(admin.user, scope: :user)

      post "#{messages_path}/#{foreign_message.id}/duplicate"

      expect(response).to have_http_status(:not_found)
      expect(Message.where(title: "Copy of Secret plans")).to be_empty
    end
  end

  describe "message attachments" do
    it "refuses an upload from a plain member" do
      login_as(plain_member.user, scope: :user)

      file = Rack::Test::UploadedFile.new(StringIO.new("hi"), "text/plain", original_filename: "hi.txt")
      expect { post "/u/#{unit.to_param}/message_attachments", params: {files: [file]} }
        .not_to change(ActiveStorage::Blob, :count)
    end

    it "refuses a plain member deleting an attachment" do
      message.attachments.attach(io: StringIO.new("plan"), filename: "plan.txt")
      attachment = message.attachments.first
      login_as(plain_member.user, scope: :user)

      delete "#{messages_path}/#{message.id}/attachments/#{attachment.id}"

      expect(ActiveStorage::Attachment.exists?(attachment.id)).to be(true)
    end
  end

  describe "recipient address book" do
    it "resolves a member of this unit for an admin" do
      neighbor = FactoryBot.create(:member, unit: unit, first_name: "Nadia")
      login_as(admin.user, scope: :user)

      post "#{messages_path}/recipients/resolve/#{neighbor.to_gid_param}", as: :turbo_stream

      expect(response.body).to include("Nadia")
    end

    it "refuses a plain member" do
      neighbor = FactoryBot.create(:member, unit: unit, first_name: "Nadia")
      login_as(plain_member.user, scope: :user)

      post "#{messages_path}/recipients/resolve/#{neighbor.to_gid_param}", as: :turbo_stream

      expect(response.body).not_to include("Nadia")
    end

    it "does not resolve a member of another unit" do
      stranger = FactoryBot.create(:member, unit: other_unit, first_name: "Stanislaw")
      login_as(admin.user, scope: :user)

      post "#{messages_path}/recipients/resolve/#{stranger.to_gid_param}", as: :turbo_stream

      expect(response).to have_http_status(:not_found)
    end

    it "does not resolve another unit's event" do
      event = FactoryBot.create(:event, unit: other_unit)
      login_as(admin.user, scope: :user)

      post "#{messages_path}/recipients/resolve/#{event.to_gid_param}", as: :turbo_stream

      expect(response).to have_http_status(:not_found)
    end

    it "does not resolve other kinds of record" do
      login_as(admin.user, scope: :user)

      post "#{messages_path}/recipients/resolve/#{other_unit.to_gid_param}", as: :turbo_stream

      expect(response).to have_http_status(:not_found)
    end
  end
end
