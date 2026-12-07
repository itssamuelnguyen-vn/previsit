require "rails_helper"

RSpec.describe "Confirmations", type: :request do
  let(:user) { create(:user, :unconfirmed) }
  let(:token) { user.generate_token_for(:email_confirmation) }

  describe "GET /confirmations/:token" do
    it "shows a confirm button and does not confirm yet (mail scanners open links)", :aggregate_failures do
      get confirmation_path(token)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Confirm my email")
      expect(user.reload).not_to be_confirmed
    end
  end

  describe "PATCH /confirmations/:token" do
    context "with a fresh token" do
      it "confirms the account and sends the user to sign in, without signing in", :aggregate_failures do
        patch confirmation_path(token)

        expect(user.reload).to be_confirmed
        expect(response).to redirect_to(new_session_path)
        follow_redirect!
        expect(response.body).to include("Your email is confirmed. You can sign in now.")
        expect(response.body).not_to include("Signed in as")
      end
    end

    context "when the token was already used" do
      it "does not confirm again and shows the invalid-link message" do
        patch confirmation_path(token)
        patch confirmation_path(token)
        follow_redirect!

        expect(response.body).to include("The confirmation link is invalid or has expired.")
      end
    end

    context "when the token is older than 24 hours" do
      it "leaves the account unconfirmed", :aggregate_failures do
        token
        travel 25.hours
        patch confirmation_path(token)

        expect(user.reload).not_to be_confirmed
        expect(response).to redirect_to(new_session_path)
      end
    end
  end
end
