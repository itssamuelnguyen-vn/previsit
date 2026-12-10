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

  # BR-004, BR-005: the doctor's appointment page (v0.2 PR 3).
  describe "for the doctor's appointment page" do
    let(:slot_doctor) { build_stubbed(:user, :doctor) }
    let(:appointment) { build_stubbed(:appointment, availability_slot: build_stubbed(:availability_slot, doctor: slot_doctor)) }

    permissions :show_to_doctor? do
      it "BR-004: lets the doctor of the appointment see it" do
        expect(policy).to permit(slot_doctor, appointment)
      end

      it "BR-004, BR-005: does not let another doctor, the patient or a signed-out visitor see it", :aggregate_failures do
        expect(policy).not_to permit(build_stubbed(:user, :doctor), appointment)
        expect(policy).not_to permit(appointment.patient, appointment)
        expect(policy).not_to permit(nil, appointment)
      end
    end

    permissions :retry_summary? do
      it "BR-052: lets the doctor of a booked appointment retry its summary" do
        expect(policy).to permit(slot_doctor, appointment)
      end

      it "BR-052: refuses a cancelled appointment, even for its doctor" do
        expect(policy).not_to permit(slot_doctor, build_stubbed(:appointment, :cancelled, availability_slot: appointment.availability_slot))
      end

      it "BR-052: does not let another doctor, the patient or a signed-out visitor retry", :aggregate_failures do
        expect(policy).not_to permit(build_stubbed(:user, :doctor), appointment)
        expect(policy).not_to permit(appointment.patient, appointment)
        expect(policy).not_to permit(nil, appointment)
      end
    end
  end

  # A separate scope on purpose: widening Scope would let the patient's pages find a doctor's appointment and answer
  # "not allowed" instead of 404 (the lesson of BookableScope, PR #44).
  describe "DoctorScope" do
    let(:doctor) { create(:user, :doctor) }
    let!(:booked) { create(:appointment, availability_slot: create(:availability_slot, doctor: doctor)) }
    let!(:cancelled) do
      create(:appointment, :cancelled, availability_slot: create(:availability_slot, doctor: doctor, starts_at: 2.days.from_now.change(min: 0)))
    end

    before { create(:appointment) } # another doctor's

    it "BR-004: gives a doctor every appointment of their own slots, cancelled ones included" do
      expect(described_class::DoctorScope.new(doctor, Appointment).resolve).to contain_exactly(booked, cancelled)
    end

    it "gives a patient and a signed-out visitor none", :aggregate_failures do
      expect(described_class::DoctorScope.new(booked.patient, Appointment).resolve).to be_empty
      expect(described_class::DoctorScope.new(nil, Appointment).resolve).to be_empty
    end

    it "leaves Scope as it was: a doctor still sees none there (the patient's pages stay 404 for doctors)" do
      expect(described_class::Scope.new(doctor, Appointment).resolve).to be_empty
    end
  end
end
