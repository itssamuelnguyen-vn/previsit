require "rails_helper"

# A visitor is signed in when the nightly reset runs (BR-064). Their browser keeps the sign-in cookie, but the
# session row it names is gone. The next request must treat them as signed out: no 500, no one else's account.
RSpec.describe "After the nightly demo reset", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  let!(:visitor) { create(:user, email_address: "visitor@example.com", password: "fixture-pass-123") }

  def reset
    expect { DemoReset.call }.to output(/Seeds:/).to_stdout
  end

  before do
    post session_path, params: { email_address: "visitor@example.com", password: "fixture-pass-123" }
    expect(response).to redirect_to(appointments_path)
  end

  describe "BR-064: a sign-in cookie whose session was deleted" do
    it "leads a signed-in page to the sign-in page, not to an error", :aggregate_failures do
      reset

      get appointments_path
      expect(response).to redirect_to(new_session_path)
      follow_redirect!
      expect(response).to have_http_status(:ok)
    end

    it "still shows the public home page, signed out", :aggregate_failures do
      reset

      get root_path(locale: :en)
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("Signed in as")
    end

    it "does not sign the visitor in as someone who signed in after the reset", :aggregate_failures do
      reset
      User.find_by!(email_address: "patient1@example.com").sessions.create!

      get appointments_path
      expect(response).to redirect_to(new_session_path)
    end
  end
end
