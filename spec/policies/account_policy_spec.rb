require "rails_helper"

# BR-065: the Account page. The record is the signed-in user. The controller finds that user through
# AccountPolicy::Scope first, so a doctor gets a 404 there; the permissions below are the second layer.
RSpec.describe AccountPolicy, type: :policy do
  subject(:policy) { described_class }

  let(:patient) { build_stubbed(:user) }

  permissions :show? do
    it "BR-065: lets a patient see their own account page" do
      expect(policy).to permit(patient, patient)
    end

    it "BR-065: does not let a doctor, another patient or a signed-out visitor in", :aggregate_failures do
      doctor = build_stubbed(:user, :doctor)
      expect(policy).not_to permit(doctor, doctor)
      expect(policy).not_to permit(build_stubbed(:user), patient)
      expect(policy).not_to permit(nil, patient)
    end
  end

  permissions :update? do
    it "BR-065: lets a patient change their own display name" do
      expect(policy).to permit(patient, patient)
    end

    it "BR-065: refuses a shared demo patient, whose name is read-only" do
      demo = build_stubbed(:user, email_address: "patient1@example.com")

      expect(policy).not_to permit(demo, demo)
    end

    it "BR-065: refuses a doctor" do
      doctor = build_stubbed(:user, :doctor)

      expect(policy).not_to permit(doctor, doctor)
    end
  end

  describe AccountPolicy::Scope do
    it "BR-065: holds only the signed-in patient; nothing for a doctor or a visitor", :aggregate_failures do
      patient = create(:user)
      other = create(:user)
      doctor = create(:user, :doctor)

      expect(described_class.new(patient, User).resolve).to contain_exactly(patient)
      expect(described_class.new(doctor, User).resolve).to be_empty
      expect(described_class.new(nil, User).resolve).to be_empty
      expect(other).to be_persisted
    end
  end
end
