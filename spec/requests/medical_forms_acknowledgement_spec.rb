require "rails_helper"

# The RSVP acknowledgement for events needing medical form C (#10).
describe "medical forms acknowledgement on RSVPs", type: :request do
  let(:member) { FactoryBot.create(:member, :admin) }
  let(:unit) { member.unit }
  let(:starts) { 5.days.from_now.change(hour: 14) }
  let!(:camp) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, medical_forms_required: true,
      starts_at: starts, ends_at: starts + 4.days, rsvp_closes_at: starts - 1.day)
  end
  let!(:campout) do
    FactoryBot.create(:event, :published, :requires_rsvp, unit: unit, medical_forms_required: true,
      starts_at: starts, ends_at: starts + 1.day, rsvp_closes_at: starts - 1.day)
  end

  def sheet(event)
    login_as(member.user, scope: :user)
    get new_unit_event_family_rsvp_path(unit, event, unit_membership_id: member.id)
    response.body
  end

  def rsvp(event, response, acknowledged: nil)
    login_as(member.user, scope: :user)
    params = {unit_memberships: {member.id.to_s => {response: response}}}
    params[:medical_forms_acknowledged] = acknowledged if acknowledged
    post unit_event_family_rsvps_path(unit, event, format: :turbo_stream), params: params
  end

  it "asks on the RSVP sheet for events needing form C" do
    expect(sheet(camp)).to include("MED FORMS A, B and C are required.")
    expect(sheet(camp)).to include("I affirm that I have valid forms")
  end

  it "doesn't ask for A and B only" do
    expect(sheet(campout)).not_to include("MED FORMS")
  end

  it "doesn't ask while the unit has it switched off" do
    unit.settings(:medical_forms).update!(rsvp_acknowledgement: "false")
    expect(sheet(camp)).not_to include("MED FORMS")
  end

  it "uses the unit's own wording" do
    unit.settings(:medical_forms).update!(acknowledgement_text: "Bring your forms to check-in.")
    expect(sheet(camp)).to include("Bring your forms to check-in.")
    expect(sheet(camp)).not_to include("I affirm")
  end

  it "won't save Going! without the box ticked" do
    rsvp(camp, "accepted")
    expect(response).to have_http_status(:unprocessable_entity)
    expect(camp.rsvps.count).to eq(0)
  end

  it "saves Going! with the box ticked" do
    rsvp(camp, "accepted", acknowledged: "1")
    expect(camp.rsvps.find_by(unit_membership: member)).to be_accepted
  end

  it "saves Regrets without it" do
    rsvp(camp, "declined")
    expect(camp.rsvps.find_by(unit_membership: member)).to be_declined
  end

  it "saves the setting and wording from Policies" do
    login_as(member.user, scope: :user)
    patch unit_path(unit), params: {settings: {medical_forms: {rsvp_acknowledgement: "false", acknowledgement_text: "Forms at check-in."}}}
    expect(unit.reload.medical_forms_acknowledgement?).to be(false)
    expect(unit.medical_forms_acknowledgement_text).to eq("Forms at check-in.")
  end
end
