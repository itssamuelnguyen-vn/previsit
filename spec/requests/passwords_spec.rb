require "rails_helper"

RSpec.describe "Passwords", type: :request do
  describe "PATCH /passwords/:token" do
    describe "BR-008: a password reset proves the email, so it confirms the account" do
      let(:user) { create(:user, :unconfirmed) }

      it "confirms an unconfirmed account after a successful reset", :aggregate_failures do
        # TEST FIXTURE ONLY — not a real secret
        patch password_path(user.password_reset_token), params: { password: "new-password1", password_confirmation: "new-password1" }

        expect(response).to redirect_to(new_session_path)
        expect(user.reload).to be_confirmed
      end
    end
  end
end
