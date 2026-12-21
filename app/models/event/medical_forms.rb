# Medical forms an event's attendees need (#10). Organizers switch them on (the event form does
# it for them when the dates include a night); which forms is worked out from the dates: A and B
# always, and C as well when the event runs 72 hours or more with a night in it. All-day events
# have no exact hours, so there 3 or more nights stands in for 72 hours.
module Event::MedicalForms
  extend ActiveSupport::Concern

  FORM_C_HOURS = 72
  FORM_C_ALL_DAY_NIGHTS = 3

  # "AB", "ABC", or nil when the event doesn't require medical forms.
  def medical_forms
    return nil unless medical_forms_required?

    medical_form_c? ? "ABC" : "AB"
  end

  def medical_form_c?
    return false unless medical_forms_required? && starts_at && ends_at

    nights = (ends_at.to_date - starts_at.to_date).to_i
    return false unless nights.positive?

    all_day? ? nights >= FORM_C_ALL_DAY_NIGHTS : (ends_at - starts_at) >= FORM_C_HOURS.hours
  end

  # RSVPs saying someone is going must confirm the forms: only for form C, and only while the
  # unit asks for it (Unit Settings > Policies).
  def medical_forms_acknowledgement?
    medical_form_c? && unit.medical_forms_acknowledgement?
  end
end
