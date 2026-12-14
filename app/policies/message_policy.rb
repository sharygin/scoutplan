# encapsulates Message permission for a UnitMembership
#
# Admins can always write messages. A unit can also let event organizers, adult members and/or
# youth members send them (Unit Settings → Policies); those senders work with their own messages
# only. Youth protection: parents of youth recipients and of a youth author are always copied
# (MessagesController#scope_recipients!).
class MessagePolicy < UnitContextPolicy
  def initialize(membership, message)
    @membership = membership
    @message = message
    super
  end

  def index?
    sender?
  end

  def drafts?
    index?
  end

  def sent?
    index?
  end

  def show?
    admin? || author?
  end

  def create?
    sender?
  end

  def destroy?
    admin? || (author? && sender? && @message.editable?)
  end

  def create_pending?
    draft?
  end

  def new?
    draft?
  end

  def edit?
    (admin? || author?) && @message.editable?
  end

  def draft?
    sender?
  end

  def outbox?
    sender?
  end

  def duplicate?
    admin? || (author? && sender?)
  end

  # write as someone else, and see everyone's messages
  def send_on_behalf?
    admin?
  end

  def sender?
    return true if admin?
    return false if @membership.nil? || @membership.status_inactive?

    unit = @membership.unit
    return unit.youth_send_messages? if @membership.youth?
    return false unless @membership.adult?
    return true if organizer? && unit.event_organizers_send_messages?

    unit.members_send_messages?
  end

  private

  def author?
    @membership.present? && @message.try(:author) == @membership
  end
end
