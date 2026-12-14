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

    # a member is resolved alone here; their parents are added below, as for any youth
    members = resolveable.is_a?(UnitMembership) ? [resolveable] : resolveable.recipients
    @recipients = with_guardians_unless_family(members)
  end

  def resolve_tag
    return unless (tag_name = params[:tag_name]).present?

    recipients = current_unit.unit_memberships.tagged_with(tag_name).select(&:contactable?)
    @recipients = with_guardians_unless_family(recipients)
  end

  private

  # youth protection: picking youth adds their parents, unless a parent is writing only to their
  # own family (see Message::YouthProtection)
  def with_guardians_unless_family(members)
    return members if Message::YouthProtection.family_only?(current_member, members)

    MessageRecipient.with_guardians(members)
  end
end
