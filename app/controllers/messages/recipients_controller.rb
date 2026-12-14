class Messages::RecipientsController < UnitContextController
  # the address book lists the whole unit, so it's for those who can write messages
  before_action { authorize Message, :new? }

  # only these may be resolved, and only when they belong to this unit
  RESOLVABLE = [Message::DistributionList, Event, UnitMembership].freeze

  def index; end

  # given a key, resolve it to a collection of unit memberships
  #
  def resolve
    return unless (gid = params[:gid]).present?

    resolveable = GlobalID::Locator.locate(gid, only: RESOLVABLE)
    raise ActiveRecord::RecordNotFound unless resolveable && resolveable.unit == current_unit

    @recipients = MessageRecipient.with_guardians(resolveable.recipients)
  end

  def resolve_tag
    return unless (tag_name = params[:tag_name]).present?

    recipients = current_unit.unit_memberships.tagged_with(tag_name).select(&:contactable?)
    @recipients = MessageRecipient.with_guardians(recipients)
  end
end
