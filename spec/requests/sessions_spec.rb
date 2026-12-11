require "rails_helper"

RSpec.describe "Sessions", type: :request do
  describe "POST /session" do
    # TEST FIXTURE ONLY — not a real secret
    let(:password) { "fixture-pass-123" }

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

      it "signs in and goes to My appointments", :aggregate_failures do
        sign_in("ready@example.com")

        expect(response).to redirect_to(appointments_path)
        follow_redirect!
        expect(response.body).to include("Signed in as")
      end
    end
  end

  describe "where signing in leads" do
    # TEST FIXTURE ONLY — not a real secret
    let(:password) { "fixture-pass-123" }
    let(:doctor) { create(:user, :doctor, password: password) }

    def sign_in_as(user, locale: :en)
      post session_path(locale: locale), params: { email_address: user.email_address, password: password }
    end

    it "takes a doctor to the Schedule page, in the language of the sign-in page", :aggregate_failures do
      sign_in_as(doctor)
      expect(response).to redirect_to(availability_slots_path(locale: :en))

      delete session_path
      sign_in_as(doctor, locale: :vi)
      expect(response).to redirect_to(availability_slots_path(locale: :vi))
    end

    # PR B (owner's plan, 2026-12-10): a patient's work is their appointments, not the page that explains the app.
    it "takes a patient to My appointments, in the language of the sign-in page", :aggregate_failures do
      patient = create(:user, password: password)
      sign_in_as(patient)
      expect(response).to redirect_to(appointments_path(locale: :en))

      delete session_path
      post session_path(locale: :vi), params: { email_address: patient.email_address, password: password }
      expect(response).to redirect_to(appointments_path(locale: :vi))
    end

    it "goes back to the page that asked for sign in, when it is a page of this app" do
      get availability_slots_path(locale: :vi, week: "2026-12-14") # signed out: sent to sign in first
      sign_in_as(doctor)

      expect(response).to redirect_to("http://www.example.com/vi/schedule?week=2026-12-14")
    end

    # Open redirect: the stored page must never send the user to another site. A forged X-Forwarded-Host makes
    # Rails see the request as http://evil.example/..., so that is the URL request_authentication stores.
    it "ignores a stored page on another host and uses the normal page instead", :aggregate_failures do
      get availability_slots_path(locale: :en), headers: { "X-Forwarded-Host" => "evil.example" }
      sign_in_as(doctor)

      expect(response).to redirect_to(availability_slots_path(locale: :en))
      expect(response.location).not_to include("evil.example")
    end
  end
end
