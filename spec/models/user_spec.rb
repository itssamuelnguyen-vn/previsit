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

  describe "BR-006 / BR-007: one account per email, never shown by validation" do
    context "when another account already uses the email" do
      before { create(:user, email_address: "taken@example.com") }

      let(:user) { build(:user, email_address: "TAKEN@example.com") }

      it "passes validation, so the sign-up page cannot reveal the account", :aggregate_failures do
        expect(user).to be_valid
        expect(user.errors).to be_empty
      end

      it "is still rejected by the unique index" do
        expect { user.save! }.to raise_error(ActiveRecord::RecordNotUnique, /index_users_on_email_address/)
      end
    end
  end

  describe "BR-007 / BR-008: email confirmation" do
    let(:user) { create(:user, :unconfirmed) }
    let(:token) { user.generate_token_for(:email_confirmation) }

    context "when the account has not confirmed its email" do
      it "is not confirmed" do
        expect(user).not_to be_confirmed
      end
    end

    context "with a fresh confirmation token" do
      it "finds the user, and confirm! marks the account as confirmed", :aggregate_failures do
        found = described_class.find_by_token_for(:email_confirmation, token)

        expect(found).to eq(user)
        found.confirm!
        expect(found.reload).to be_confirmed
      end
    end

    context "when the token was already used" do
      it "no longer finds the user" do
        token
        user.confirm!

        expect(described_class.find_by_token_for(:email_confirmation, token)).to be_nil
      end
    end

    context "when the token is older than 24 hours" do
      it "no longer finds the user" do
        token
        travel 25.hours

        expect(described_class.find_by_token_for(:email_confirmation, token)).to be_nil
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
