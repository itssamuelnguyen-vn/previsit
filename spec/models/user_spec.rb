require "rails_helper"

RSpec.describe User, type: :model do
  describe "BR-001: roles" do
    context "when a user is created without a role" do
      # TEST FIXTURE ONLY — not a real secret
      let(:user) { described_class.create!(email_address: "new@example.com", password: "password") }

      it "is a patient by default" do
        expect(user.reload.role).to eq("patient")
      end
    end

    context "when the role is not in the list" do
      let(:user) { build(:user, role: "admin") }

      it "is not valid", :aggregate_failures do
        expect(user).not_to be_valid
        expect(user.errors[:role]).to include("is not included in the list")
      end
    end

    context "when validations are skipped" do
      let(:user) { create(:user) }

      it "is rejected by the users_role_check constraint" do
        expect { user.update_column(:role, "admin") }
          .to raise_error(ActiveRecord::CheckViolation, /users_role_check/)
      end
    end
  end

  describe "associations" do
    context "when a doctor with a profile is destroyed" do
      let!(:profile) { create(:doctor_profile) }

      it "destroys the doctor profile too" do
        expect { profile.user.destroy }.to change(DoctorProfile, :count).by(-1)
      end
    end
  end
end
