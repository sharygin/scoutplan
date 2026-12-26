require "rails_helper"

RSpec.describe Unit::Reachability do
  let(:unit) { FactoryBot.create(:unit) }

  def member(*traits, email: "someone-#{SecureRandom.hex(4)}@example.org", phone: nil, via: {via_email: true, via_sms: true}, **attributes)
    FactoryBot.create(:member, *traits, unit: unit, **attributes).tap do |member|
      member.user.update!(email: email, phone: phone)
      member.settings(:communication).update!(via)
    end
  end

  def reason(member)
    described_class.new(unit).reason(member)
  end

  it "goes by an adult's details and switches" do
    expect(reason(member)).to be_nil
    expect(reason(member(email: nil, phone: "+15035550142"))).to be_nil
    expect(reason(member(email: nil))).to eq(:no_details)
    expect(reason(member(phone: "+15035550142", via: {via_email: false, via_sms: false}))).to eq(:switched_off)
    expect(reason(member(via: {via_email: false, via_sms: true}))).to eq(:switched_off)
  end

  it "goes by a youth's parents, whatever the youth's own details" do
    scout = member(:youth, email: nil)
    with_email = member(:youth)
    expect([reason(scout), reason(with_email)]).to eq(%i[no_parents no_parents])

    parent = member(email: nil)
    MemberRelationship.create!(parent_unit_membership: parent, child_unit_membership: scout)
    expect(reason(scout)).to eq(:parents)

    MemberRelationship.create!(parent_unit_membership: member(status: :registered), child_unit_membership: scout)
    expect(reason(scout)).to be_nil
  end

  it "ignores inactive parents" do
    scout = member(:youth)
    MemberRelationship.create!(parent_unit_membership: member(status: :inactive), child_unit_membership: scout)
    expect(reason(scout)).to eq(:no_parents)
  end

  it "notices a change at once" do
    adult = member
    adult.settings(:communication).update!(via_email: false)
    expect(reason(adult)).to eq(:switched_off)
  end
end
