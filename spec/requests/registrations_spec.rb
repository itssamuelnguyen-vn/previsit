require "rails_helper"

RSpec.describe "Registrations", type: :request do
  describe "POST /registration" do
    # TEST FIXTURE ONLY — not a real secret
    let(:valid_user_params) do
      { email_address: "new.patient@example.com", password: "password123", password_confirmation: "password123" }
    end

    context "with a valid email and password" do
      it "creates the user, signs them in and redirects to the home page", :aggregate_failures do
        expect { post registration_path, params: { user: valid_user_params } }.to change(User, :count).by(1)
        expect(response).to redirect_to(root_path)

        follow_redirect!
        expect(response.body).to include("Signed in as")
        expect(response.body).to include("new.patient@example.com")
      end
    end

    describe "BR-002: nobody can choose the doctor role when signing up" do
      context "when the form sends role: doctor" do
        it "creates a patient", :aggregate_failures do
          post registration_path, params: { user: valid_user_params.merge(role: "doctor") }

          expect(response).to redirect_to(root_path)
          expect(User.find_by!(email_address: "new.patient@example.com")).to be_patient
        end
      end
    end

    describe "BR-006: a valid, unused email and a password of at least 8 characters" do
      context "when the email is already used, with different letter case" do
        before { create(:user, email_address: "taken@example.com") }

        it "does not create the user and shows the form again", :aggregate_failures do
          expect { post registration_path, params: { user: valid_user_params.merge(email_address: "TAKEN@example.com") } }
            .not_to change(User, :count)
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include("has already been taken")
        end
      end

      context "when the password is shorter than 8 characters" do
        it "does not create the user and shows the form again", :aggregate_failures do
          expect { post registration_path, params: { user: valid_user_params.merge(password: "short", password_confirmation: "short") } }
            .not_to change(User, :count)
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include("is too short (minimum is 8 characters)")
        end
      end

      context "when the email is not a valid address" do
        it "does not create the user and shows the form again", :aggregate_failures do
          expect { post registration_path, params: { user: valid_user_params.merge(email_address: "not-an-email") } }
            .not_to change(User, :count)
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include("is invalid")
        end
      end

      context "when two sign ups with the same email arrive at the same time" do
        before do
          create(:user, email_address: "taken@example.com")
          # Simulate the race: the uniqueness validation passes, so only the unique index can stop the insert.
          allow_any_instance_of(User).to receive(:valid?).and_return(true)
        end

        it "shows the form again instead of an error page", :aggregate_failures do
          post registration_path, params: { user: valid_user_params.merge(email_address: "taken@example.com") }

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include("has already been taken")
        end
      end
    end
  end
end
