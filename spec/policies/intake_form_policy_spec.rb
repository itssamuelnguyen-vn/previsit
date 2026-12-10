require "rails_helper"

RSpec.describe IntakeFormPolicy, type: :policy do
  subject(:policy) { described_class }

  let(:patient) { build_stubbed(:user) }
  let(:form) { build_stubbed(:intake_form, appointment: build_stubbed(:appointment, patient: patient)) }

  # BR-003: a patient sees and sends only the form of their own appointment. Doctors read forms on their appointment
  # page (v0.2 PR 3, BR-004).
  permissions :new?, :create?, :show? do
    it "BR-003: lets the patient of the appointment open, send and read its form" do
      expect(policy).to permit(patient, form)
    end

    it "BR-003: does not let another patient, a doctor or a signed-out visitor in", :aggregate_failures do
      expect(policy).not_to permit(build_stubbed(:user), form)
      expect(policy).not_to permit(build_stubbed(:user, :doctor), form)
      expect(policy).not_to permit(nil, form)
    end
  end
end
