require "rails_helper"

describe Event::MedicalForms do
  let(:start) { Time.zone.local(2027, 6, 4, 18) }

  def event(hours:, all_day: false, required: true)
    FactoryBot.build(:event, starts_at: start, ends_at: start + hours.hours, all_day: all_day,
      medical_forms_required: required)
  end

  it "needs no forms unless switched on" do
    expect(event(hours: 100, required: false).medical_forms).to be_nil
  end

  it "needs A and B for an overnight under 72 hours" do
    expect(event(hours: 40).medical_forms).to eq("AB")
    expect(event(hours: 71).medical_forms).to eq("AB")
  end

  it "adds C at 72 hours with a night in it" do
    expect(event(hours: 72).medical_forms).to eq("ABC")
  end

  it "needs A and B when switched on for a day event" do
    expect(event(hours: 3).medical_forms).to eq("AB")
  end

  it "counts nights for all-day events" do
    expect(event(hours: 2 * 24, all_day: true).medical_forms).to eq("AB")
    expect(event(hours: 3 * 24, all_day: true).medical_forms).to eq("ABC")
  end
end
