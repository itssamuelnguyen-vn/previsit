require "rails_helper"

RSpec.describe User, type: :model do
  describe "BR-001: roles" do
    context "when a user is created without a role" do
      # TEST FIXTURE ONLY — not a real secret
      let(:user) { described_class.create!(email_address: "new@example.com", password: "fixture-pass-123") }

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

  describe "BR-006: password rules" do
    # The error types, not the text (the text is in config/locales).
    def errors_for(password) = build(:user, password: password).tap(&:validate).errors.details[:password].pluck(:error)

    it "refuses the common passwords, whatever their letter case", :aggregate_failures do
      expect(errors_for("12345678")).to eq([ :too_common ])
      expect(errors_for("PASSWORD")).to eq([ :too_common ])
      expect(errors_for("Password123")).to eq([ :too_common ])
    end

    it "keeps every common password long enough for the length rule to let it through" do
      expect(described_class::COMMON_PASSWORDS.map(&:length)).to all(be >= 8)
    end

    it "refuses a password of only spaces, Unicode spaces too", :aggregate_failures do
      expect(errors_for(" " * 8)).to eq([ :only_spaces ])
      expect(errors_for("\u00A0" * 4 + "\t" * 4)).to eq([ :only_spaces ])
    end

    it "gives a short password only the length message" do
      expect(errors_for("   ")).to eq([ :too_short ])
    end

    it "accepts a password with spaces inside, and one that only contains a common word" do
      expect([ errors_for("my cat sleeps"), errors_for("password-for-the-clinic") ]).to eq([ [], [] ])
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

  describe "BR-065: display name" do
    def user_with(name) = build(:user, display_name: name)

    it "is optional: nil is valid" do
      expect(user_with(nil)).to be_valid
    end

    it "trims spaces, Unicode ones too, and turns a blank name into nil", :aggregate_failures do
      expect(user_with("  Ngọc Anh \t").display_name).to eq("Ngọc Anh")
      expect(user_with("\u00a0Lan\u3000").display_name).to eq("Lan") # no-break space, ideographic space
      expect(user_with("   ").display_name).to be_nil
      expect(user_with("").display_name).to be_nil
    end

    it "stores Vietnamese letters in NFC, the same whatever form the browser sent" do
      nfd = "Nguye\u0302\u0303n" # "Nguyễn" as base letters plus combining marks (macOS, iOS)

      expect(user_with(nfd).display_name).to eq("Nguyễn").and have_attributes(length: 6)
    end

    it "accepts 40 characters and refuses 41, counted after NFC", :aggregate_failures do
      expect(user_with("ễ" * 40)).to be_valid
      expect(user_with("e\u0302\u0303" * 40)).to be_valid # 120 code points sent, 40 characters stored

      too_long = user_with("a" * 41)
      expect(too_long).not_to be_valid
      expect(too_long.errors.details[:display_name]).to eq([ { error: :too_long, count: 40 } ])
    end

    it "refuses control characters (Cc) and invisible format characters (Cf)", :aggregate_failures do
      [ "Lan\nAnh", "Lan\u0000", "Lan\u200bAnh", "\u202eLan", "👨\u200d👩\u200d👧" ].each do |name|
        user = user_with(name)
        expect(user).not_to be_valid, "expected #{name.inspect} to be refused"
        expect(user.errors.messages_for(:display_name))
          .to eq([ "Your display name cannot contain line breaks or invisible characters." ])
      end
    end

    it "accepts a single emoji and punctuation" do
      expect(user_with("Lan 🌿 (demo)")).to be_valid
    end

    # SQL strings, so the value reaches PostgreSQL as written: normalizes runs even for update_column and for
    # update_all with a hash, and would turn "" into nil first.
    # One write per example: after the first error PostgreSQL refuses every command until the test's transaction ends.
    context "when validations are skipped" do
      let(:users) { described_class.where(id: create(:user).id) }

      it "refuses an empty name in the database (users_display_name_check)" do
        expect { users.update_all("display_name = ''") }
          .to raise_error(ActiveRecord::CheckViolation, /users_display_name_check/)
      end

      it "refuses 41 characters in the database (users_display_name_check)" do
        expect { users.update_all([ "display_name = ?", "a" * 41 ]) }
          .to raise_error(ActiveRecord::CheckViolation, /users_display_name_check/)
      end
    end
  end

  describe "BR-065: shared demo accounts" do
    it "are the demo patients listed in DemoAccounts, by exact email, nothing else", :aggregate_failures do
      expect(build(:user, email_address: "patient1@example.com")).to be_demo_account
      expect(build(:user, email_address: "patient2@example.com")).to be_demo_account
      expect(build(:user, email_address: "patient3@example.com")).not_to be_demo_account
      expect(build(:user, email_address: "an.nguyen@example.com")).not_to be_demo_account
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
