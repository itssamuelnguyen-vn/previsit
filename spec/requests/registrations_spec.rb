require "rails_helper"

RSpec.describe "Registrations", type: :request do
  describe "BR-064: the sign-up page says the account is deleted by the nightly demo reset" do
    it "says it in English" do
      get new_registration_path

      expect(Nokogiri::HTML(response.body).at_css("#demo-reset-notice").text)
        .to eq("This is a demo: all data, including your account, is deleted every night at about 3:00 (Vietnam time).")
    end

    it "says it in Vietnamese" do
      get new_registration_path(locale: :vi)

      expect(Nokogiri::HTML(response.body).at_css("#demo-reset-notice").text)
        .to eq("Đây là bản demo: mọi dữ liệu, kể cả tài khoản của bạn, bị xoá mỗi đêm vào khoảng 3 giờ sáng (giờ Việt Nam).")
    end
  end

  describe "POST /registration" do
    # TEST FIXTURE ONLY — not a real secret
    let(:valid_user_params) do
      { email_address: "new.patient@example.com", password: "fixture-pass-123", password_confirmation: "fixture-pass-123" }
    end

    def sign_up(params = valid_user_params)
      post registration_path, params: { user: params }
    end

    describe "BR-007: a new email" do
      it "creates an unconfirmed patient and sends a confirmation email", :aggregate_failures do
        expect { sign_up }.to change(User, :count).by(1)
          .and have_enqueued_mail(RegistrationsMailer, :confirmation)

        user = User.find_by!(email_address: "new.patient@example.com")
        expect(user).to be_patient
        expect(user).not_to be_confirmed
      end

      it "shows the check-your-email page and does not sign in", :aggregate_failures do
        sign_up

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(check_email_registration_path)
        follow_redirect!
        expect(response.body).to include("Check your email")
        expect(response.body).not_to include("Signed in as")
      end
    end

    describe "BR-007: an email that already has an account" do
      before { create(:user, email_address: "taken@example.com") }

      it "creates nothing and sends a notice to that email" do
        expect { sign_up(valid_user_params.merge(email_address: "TAKEN@example.com")) }
          .to not_change(User, :count)
          .and have_enqueued_mail(RegistrationsMailer, :already_registered)
      end

      it "gives exactly the same response as a new email", :aggregate_failures do
        sign_up(valid_user_params.merge(email_address: "taken@example.com"))
        existing = [ response.status, response.location, flash.to_h ]

        sign_up(valid_user_params.merge(email_address: "someone.new@example.com"))
        new_email = [ response.status, response.location, flash.to_h ]

        expect(existing).to eq(new_email)
        expect(response.body).not_to include("has already been taken")
      end
    end

    describe "BR-007: same cost for both emails (timing)" do
      before { create(:user, email_address: "taken@example.com") }

      it "runs bcrypt exactly once for a new email" do
        expect(BCrypt::Password).to receive(:create).once.and_call_original

        sign_up
      end

      it "runs bcrypt exactly once for an existing email" do
        expect(BCrypt::Password).to receive(:create).once.and_call_original

        sign_up(valid_user_params.merge(email_address: "taken@example.com"))
      end
    end

    describe "BR-002: nobody can choose the doctor role when signing up" do
      it "creates an unconfirmed patient even when the form sends role: doctor", :aggregate_failures do
        sign_up(valid_user_params.merge(role: "doctor"))

        user = User.find_by!(email_address: "new.patient@example.com")
        expect(user).to be_patient
        expect(user).not_to be_confirmed
      end
    end

    describe "BR-006: invalid input is shown the same way for any email" do
      before { create(:user, email_address: "taken@example.com") }

      context "when the password is shorter than 8 characters" do
        it "shows the form again for a new email and for an existing email", :aggregate_failures do
          short = { password: "short", password_confirmation: "short" }

          expect { sign_up(valid_user_params.merge(short)) }.not_to have_enqueued_mail
          new_email = response.status
          expect { sign_up(valid_user_params.merge(short).merge(email_address: "taken@example.com")) }.not_to have_enqueued_mail

          expect([ new_email, response.status ]).to eq([ 422, 422 ])
          expect(response.body).to include("Your password needs at least 8 characters.")
          expect(response.body).not_to include("has already been taken")
        end
      end

      context "when the password is a common one" do
        it "shows the form again with the reason, for a new email and for an existing email", :aggregate_failures do
          common = { password: "Password123", password_confirmation: "Password123" }

          expect { sign_up(valid_user_params.merge(common)) }.not_to have_enqueued_mail
          new_email = response.status
          expect { sign_up(valid_user_params.merge(common).merge(email_address: "taken@example.com")) }.not_to have_enqueued_mail

          expect([ new_email, response.status ]).to eq([ 422, 422 ])
          expect(response.body).to include("This password is too common and easy to guess. Please choose another one.")
        end
      end

      context "when the email is not a valid address" do
        it "does not create the user and shows the form again", :aggregate_failures do
          expect { sign_up(valid_user_params.merge(email_address: "not-an-email")) }.not_to change(User, :count)
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include("This email doesn&#39;t look right. Please check it.")
        end
      end
    end

    describe "BR-007: two sign ups with the same email at the same time" do
      before do
        create(:user, email_address: "taken@example.com")
        # Simulate the race: the first lookup does not see the other account yet, so only the unique index stops it.
        lookups = 0
        allow(User).to receive(:find_by).and_wrap_original do |original, *args|
          lookups += 1
          lookups == 1 ? nil : original.call(*args)
        end
      end

      it "sends the notice and gives the same response, not an error page", :aggregate_failures do
        expect { sign_up(valid_user_params.merge(email_address: "taken@example.com")) }
          .to have_enqueued_mail(RegistrationsMailer, :already_registered)
        expect(response).to redirect_to(check_email_registration_path)
      end
    end
  end

  describe "GET /registration/check_email" do
    it "shows the page in Vietnamese under /vi" do
      get check_email_registration_path(locale: :vi)

      expect(response.body).to include("Kiểm tra email của bạn")
    end
  end
end
