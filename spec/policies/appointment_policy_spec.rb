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

  permissions :index? do
    it "lets a patient open \"My appointments\"" do
      expect(policy).to permit(patient, Appointment)
    end

    it "does not let a doctor or a signed-out visitor open it", :aggregate_failures do
      expect(policy).not_to permit(doctor, Appointment)
      expect(policy).not_to permit(nil, Appointment)
    end
  end

  # BR-003: a patient changes only their own appointments.
  permissions :cancel? do
    let(:appointment) { build_stubbed(:appointment, patient: patient) }

    it "BR-003: lets the patient cancel their own appointment" do
      expect(policy).to permit(patient, appointment)
    end

    it "BR-003: does not let another patient, a doctor or a signed-out visitor cancel it", :aggregate_failures do
      expect(policy).not_to permit(build_stubbed(:user), appointment)
      expect(policy).not_to permit(doctor, appointment)
      expect(policy).not_to permit(nil, appointment)
    end
  end

  describe "Scope" do
    let(:patient) { create(:user) }
    let!(:own) { create(:appointment, patient: patient) }

    before { create(:appointment) } # another patient's

    it "BR-003: gives a patient only their own appointments" do
      expect(described_class::Scope.new(patient, Appointment).resolve).to contain_exactly(own)
    end

    # Doctors see their appointments with the doctor schedule (F-06, v0.2). Until then: none.
    it "gives a doctor and a signed-out visitor none for now", :aggregate_failures do
      expect(described_class::Scope.new(create(:user, :doctor), Appointment).resolve).to be_empty
      expect(described_class::Scope.new(nil, Appointment).resolve).to be_empty
    end
  end
end
