require "rails_helper"

RSpec.describe "Sessions", type: :request do
  describe "POST /session" do
    # TEST FIXTURE ONLY — not a real secret
    let(:password) { "password123" }

    def sign_in(email, pass = password)
      post session_path, params: { email_address: email, password: pass }
    end

    describe "BR-008: an unconfirmed account cannot sign in" do
      before { create(:user, :unconfirmed, email_address: "waiting@example.com", password: password) }

      context "with the correct password" do
        it "does not sign in, sends the confirmation link again and shows the check-email page", :aggregate_failures do
          expect { sign_in("waiting@example.com") }.to have_enqueued_mail(RegistrationsMailer, :confirmation)

          expect(response).to redirect_to(check_email_registration_path)
          follow_redirect!
          expect(response.body).not_to include("Signed in as")
        end
      end

      context "with a wrong password" do
        it "gives the same response as an email with no account, and sends nothing", :aggregate_failures do
          expect { sign_in("waiting@example.com", "wrong-password") }.not_to have_enqueued_mail
          unconfirmed = [ response.status, Nokogiri::HTML(response.body).at_css("#flash-alert")&.text ]

          sign_in("nobody@example.com", "wrong-password")
          unknown = [ response.status, Nokogiri::HTML(response.body).at_css("#flash-alert")&.text ]

          expect(unconfirmed).to eq(unknown)
        end
      end
    end

    context "with a wrong password" do
      before { create(:user, email_address: "ready@example.com", password: password) }

      it "shows the sign-in page again with the email kept and the password empty", :aggregate_failures do
        sign_in("ready@example.com", "wrong-password")

        expect(response).to have_http_status(:unprocessable_content)
        page = Nokogiri::HTML(response.body)
        expect(page.at_css("input#email_address")["value"]).to eq("ready@example.com")
        expect(page.at_css("input#password")["value"]).to be_nil
        expect(page.at_css("#flash-alert").text).to eq("Email or password is incorrect. Please try again.")
      end
    end

    context "with a confirmed account and the correct password" do
      before { create(:user, email_address: "ready@example.com", password: password) }

      it "signs in and goes to the home page", :aggregate_failures do
        sign_in("ready@example.com")

        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(response.body).to include("Signed in as")
      end
    end
  end
end
