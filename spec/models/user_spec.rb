require "rails_helper"

RSpec.describe User, type: :model do
  describe "BR-001: roles" do
    context "when a user is created without a role" do
      let(:user) { described_class.create!(email_address: "new@example.com", password: "password") }

      it "is a patient by default" do
        expect(user.reload.role).to eq("patient")
      end
    end

    context "when the role is not in the list" do
      let(:user) { build(:user, role: "admin") }

      it "is not valid" do
        expect(user).not_to be_valid
        expect(user.errors[:role]).to be_present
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
end
