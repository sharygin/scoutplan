# frozen_string_literal: true

# rubocop:disable Metrics/ClassLength
# rubocop:disable Metrics/AbcSize
# rubocop:disable Metrics/MethodLength
# rubocop:disable Metrics/CyclomaticComplexity
class MessagesController < UnitContextController
  before_action :find_message,      except: [:index, :drafts, :outbox, :scheduled, :sent, :new, :create]
  before_action :set_message_token, only: [:new, :edit]
  before_action :set_senders,       only: [:new, :edit]

  def index
    authorize Message
    scope = listed_messages.includes(message_recipients: [unit_membership: :user]).draft_and_queued.with_attached_attachments.order(updated_at: :desc)
    set_page_and_extract_portion_from(scope.all, per_page: [20])
  end

  def sent
    authorize Message
    scope = listed_messages.includes(message_recipients: [unit_membership: :user]).sent.with_attached_attachments.order(updated_at: :desc)
    set_page_and_extract_portion_from(scope.all, per_page: [20])
  end

  def outbox
    authorize Message
    scope = listed_messages.includes(message_recipients: [unit_membership: :user]).outbox.with_attached_attachments.order(updated_at: :desc)
    set_page_and_extract_portion_from(scope.all, per_page: [20])
  end

  def show
    authorize @message
  end

  def new
    authorize current_member.messages.new(author: current_member)
    @message = current_member.messages.new(send_at: Date.current, status: :draft)
    start_with_documents if params[:document_ids].present?
    # youth protection: a youth's message starts out copied to their parents
    return unless current_member.youth?

    current_member.parents.contactable?.each { |parent| @message.message_recipients.build(unit_membership: parent) }
  end

  def create
    authorize Message
    @message = current_unit.messages.create!(message_params)
    associate_attachments
    handle_commit
    flash.now[:notice] = @notice
  end

  def edit
    authorize @message
    # message_recipients = @message.message_recipients.includes(unit_membership: :user)
    # @recipients = message_recipients.map { |m| CandidateMessageRecipient.new(m.member, :committed, "") }
  end

  def update
    authorize @message, :edit?
    @message.update!(message_params)
    associate_attachments
    handle_commit
  end

  def destroy
    authorize @message
    @message.destroy
    # redirect_to unit_messages_path(current_unit, format: :html), notice: t("messages.notices.delete_success")
  end

  def duplicate
    authorize @message
    new_message = @message.dup
    redirect_to edit_unit_message_path(current_unit, new_message), notice: t("messages.notices.duplicate_success")
  end

  def unpin
    redirect_to unit_messages_path(current_unit), notice: t("messages.notices.unpin_success")
  end

  private

  # Written from the document library: starts with links to the documents picked there
  def start_with_documents
    documents = UnitDocumentPolicy::Scope.new(current_member, current_unit.documents).resolve
      .where(id: params[:document_ids]).by_title.to_a
    return if documents.empty?

    @shared_documents = documents
    @message.title = documents.one? ? documents.first.title : t("document_library.message.subject")
    @message.body = render_to_string(partial: "messages/form/shared_documents", formats: [:html], locals: { documents: documents })
  end

  def associate_attachments
    return unless params[:blob_ids].present?

    # only blobs freshly uploaded through MessageAttachmentsController#create, which aren't attached
    # to anything yet; an id belonging to an existing record's file would otherwise be mailed out
    ActiveStorage::Blob.unattached.where(id: params[:blob_ids]).find_each do |blob|
      ActiveStorage::Attachment.create!(name: "attachments", record: @message, blob: blob)
    end
  end

  # def set_addressables
  #   lists = current_unit.distribution_lists
  #   events = current_unit.events.includes(event_rsvps: [unit_membership: :user]).published.rsvp_required.recent_and_future
  #   members = current_unit.members.includes(:setting_objects, :event_rsvps,
  #                                           user: :setting_objects).order("users.last_name, users.first_name")

  #   @addressables = MessagingSearchResult.to_a(lists + events + members)
  # end

  def handle_commit
    @dismiss_modal = true

    case params[:commit]

    # save draft
    when t("messages.captions.save_draft")
      @message.update(status: :draft)
      @notice = t("messages.notices.draft_saved")

    when "Delete Draft"
      @message.destroy

    # send preview
    when t("messages.captions.send_preview")
      @dismiss_modal = false
      MessageNotifier.with(message: @message, preview: true).deliver_later(current_member)
      @notice = t("messages.notices.preview_sent")

    # submit for approval
    when t("Submit for Approval")
      if MessagePolicy.new(current_member, @message).create_pending?
        @message.update(status: :pending)
        @notice = t("messages.notices.pending_success")
      end

    # schedule
    when t("messages.captions.schedule_and_save")
      if !MessagePolicy.new(current_member, @message).create?
        @notice = "You aren't authorized to do that"
      elsif youth_protection_satisfied?
        @message.update(status: :queued)
        @notice = t("messages.notices.message_sent")
      end

    # send now
    when t("messages.captions.send_message")
      if !MessagePolicy.new(current_member, @message).create?
        @notice = "You aren't authorized to do that"
      elsif youth_protection_satisfied?
        @message.update!(status: :outbox)
        @notice = t("messages.notices.message_sent")
      end
    end
  end

  def message_params
    result = params.require(:message).permit(:id, :title, :body, :audience, :member_type,
                                             :member_status, :send_at, :author_id, :cohort_name,
                                             message_recipients_keys: [])
    result.merge!(sender: current_member)
    scope_author!(result)
    scope_recipients!(result)
    result
  end

  # Only an admin may write on behalf of someone else, and then only as one of the unit's eligible
  # senders. Anyone else keeps the message's current author (themselves, for a new message).
  def scope_author!(attrs)
    requested = attrs.delete(:author_id)
    on_behalf = requested.present? && MessagePolicy.new(current_member, @message || Message).send_on_behalf?
    if on_behalf && eligible_senders.exists?(id: requested)
      attrs[:author_id] = requested
    elsif @message.nil?
      attrs[:author_id] = current_member.id
    end
  end

  # recipients must be members of this unit
  def scope_recipients!(attrs)
    return unless attrs.key?(:message_recipients_keys)

    attrs[:message_recipients_keys] = current_unit.unit_memberships.where(id: attrs[:message_recipients_keys]).pluck(:id)
  end

  # see Message::YouthProtection; a refused message stays a draft and the toast says why
  def youth_protection_satisfied?
    @message.reload
    return true if Message::YouthProtection.new(author: @message.author, recipients: @message.recipients).satisfied?

    @message.update(status: :draft)
    flash.now[:alert] = t("messages.notices.youth_protection")
    false
  end

  # admins see every message; anyone else allowed to send sees their own
  def listed_messages
    return current_unit.messages if policy(Message).send_on_behalf?

    current_unit.messages.where(author_id: current_member.id)
  end

  def find_message
    @message = current_unit.messages.find(params[:id] || params[:message_id])
  end

  def set_message_token
    @message_token = SecureRandom.hex(10)
  end

  def set_senders
    @eligible_senders = eligible_senders.includes(:user).order("users.first_name, users.last_name")
  end

  def eligible_senders
    current_unit.members.adult.status_active_and_registered
  end
end

# rubocop:enable Metrics/CyclomaticComplexity
# rubocop:enable Metrics/MethodLength
# rubocop:enable Metrics/AbcSize
# rubocop:enable Metrics/ClassLength
