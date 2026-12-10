require "rails_helper"

RSpec.describe AvailabilitySlotPolicy, type: :policy do
  # `permit(user, record)` builds the policy with that user and record and calls the method named in `permissions`.
  subject(:policy) { described_class }

  # build_stubbed, not create: a policy only reads attributes, so no database rows are needed. Unlike build, it
  # gives each record a fake id, so "same doctor" checks compare real ids and never nil == nil.
  let(:doctor) { build_stubbed(:user, :doctor) }
  let(:other_doctor) { build_stubbed(:user, :doctor) }
  let(:patient) { build_stubbed(:user) }

  permissions :index? do
    it "lets a doctor open the Schedule page" do
      expect(policy).to permit(doctor, AvailabilitySlot)
    end

    it "does not let a patient or a signed-out visitor open it", :aggregate_failures do
      expect(policy).not_to permit(patient, AvailabilitySlot)
      expect(policy).not_to permit(nil, AvailabilitySlot)
    end
  end

  permissions :create? do
    it "BR-011: lets a doctor create a slot" do
      # The class, not a slot: on the "new" page no slot exists yet, and create? does not need one.
      expect(policy).to permit(doctor, AvailabilitySlot)
    end

    it "BR-011: does not let a patient or a signed-out visitor create a slot", :aggregate_failures do
      expect(policy).not_to permit(patient, AvailabilitySlot)
      expect(policy).not_to permit(nil, AvailabilitySlot)
    end
  end

  permissions :destroy? do
    let(:slot) { build_stubbed(:availability_slot, doctor: doctor) }

    it "BR-013: lets a doctor delete their own slot" do
      expect(policy).to permit(doctor, slot)
    end

    it "BR-013: does not let another doctor, a patient or a signed-out visitor delete it", :aggregate_failures do
      expect(policy).not_to permit(other_doctor, slot)
      expect(policy).not_to permit(patient, slot)
      expect(policy).not_to permit(nil, slot)
    end
  end

  describe "Scope" do
    # Scope runs a real query, so these records must be in the database.
    let(:doctor) { create(:user, :doctor) }
    let!(:own_slot) { create(:availability_slot, doctor: doctor) }

    before { create(:availability_slot) } # another doctor's slot

    it "gives a doctor only their own slots (the Schedule page)" do
      resolved = described_class::Scope.new(doctor, AvailabilitySlot).resolve

      expect(resolved).to contain_exactly(own_slot)
    end

    # Otherwise the Schedule page would find a patient's slot and answer "not allowed" instead of 404.
    it "gives a patient and a signed-out visitor no slots", :aggregate_failures do
      expect(described_class::Scope.new(create(:user), AvailabilitySlot).resolve).to be_empty
      expect(described_class::Scope.new(nil, AvailabilitySlot).resolve).to be_empty
    end
  end

  describe "BookableScope (the booking page)" do
    let!(:free_slot) { create(:availability_slot) }

    before { create(:appointment, availability_slot: create(:availability_slot)) } # booked by someone else

    it "gives a patient only the slots they can book now" do
      resolved = described_class::BookableScope.new(create(:user), AvailabilitySlot).resolve

      expect(resolved).to contain_exactly(free_slot)
    end

    it "gives a doctor and a signed-out visitor no slots", :aggregate_failures do
      expect(described_class::BookableScope.new(create(:user, :doctor), AvailabilitySlot).resolve).to be_empty
      expect(described_class::BookableScope.new(nil, AvailabilitySlot).resolve).to be_empty
    end
  end
end
