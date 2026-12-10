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

    context "when specialty is not one of the codes" do
      let(:profile) { build(:doctor_profile, specialty: "General practice") }

      it "is not valid", :aggregate_failures do
        expect(profile).not_to be_valid
        expect(profile.errors[:specialty]).to include("is not included in the list")
      end
    end
  end

  # The specialty is stored as a code and shown through the locale files, like the doctor's title.
  describe "specialty names" do
    it "has an English and a Vietnamese name for every code", :aggregate_failures do
      described_class.specialties.each_key do |code|
        expect(I18n.t("specialties.#{code}", locale: :en)).to be_present
        expect(I18n.t("specialties.#{code}", locale: :vi)).to be_present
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

    it "rejects a specialty that is not one of the codes (doctor_profiles_specialty_check)" do
      profile = create(:doctor_profile)

      expect { profile.update_column(:specialty, "General practice") }
        .to raise_error(ActiveRecord::CheckViolation, /doctor_profiles_specialty_check/)
    end
  end
end
