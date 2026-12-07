require "rails_helper"

RSpec.describe DoctorProfile, type: :model do
  describe "validations" do
    context "with the default factory" do
      let(:profile) { build(:doctor_profile) }

      it "is valid" do
        expect(profile).to be_valid
      end
    end

    context "when display_name is blank" do
      let(:profile) { build(:doctor_profile, display_name: "") }

      it "is not valid", :aggregate_failures do
        expect(profile).not_to be_valid
        expect(profile.errors[:display_name]).to include("can't be blank")
      end
    end

    context "when specialty is blank" do
      let(:profile) { build(:doctor_profile, specialty: "") }

      it "is not valid", :aggregate_failures do
        expect(profile).not_to be_valid
        expect(profile.errors[:specialty]).to include("can't be blank")
      end
    end
  end

  describe "BR-001: only doctors have a profile" do
    context "when the user is a patient" do
      let(:profile) { build(:doctor_profile, user: build(:user)) }

      it "is not valid", :aggregate_failures do
        expect(profile).not_to be_valid
        expect(profile.errors[:user]).to include("must be a doctor")
      end
    end
  end

  describe "database constraints" do
    context "when the doctor already has a profile" do
      let!(:first_profile) { create(:doctor_profile) }

      it "rejects a second profile for the same doctor" do
        expect { create(:doctor_profile, user: first_profile.user) }
          .to raise_error(ActiveRecord::RecordNotUnique, /index_doctor_profiles_on_user_id/)
      end
    end
  end
end
