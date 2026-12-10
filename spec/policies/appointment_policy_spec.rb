require "rails_helper"

RSpec.describe AppointmentPolicy, type: :policy do
  subject(:policy) { described_class }

  let(:doctor) { build_stubbed(:user, :doctor) }
  let(:patient) { build_stubbed(:user) }

  # BR-001, BR-003: only a patient books, and the controller always books for Current.user.
  permissions :new?, :create? do
    it "lets a patient open the booking page and book" do
      expect(policy).to permit(patient, Appointment)
    end

    it "does not let a doctor or a signed-out visitor book", :aggregate_failures do
      expect(policy).not_to permit(doctor, Appointment)
      expect(policy).not_to permit(nil, Appointment)
    end
  end
end
