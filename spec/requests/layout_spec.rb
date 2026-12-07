require "rails_helper"

RSpec.describe "Layout", type: :request do
  # Counts elements in the page, without a browser.
  def count(selector)
    Nokogiri::HTML(response.body).css(selector).size
  end

  describe "every page" do
    it "has a skip link to the main content and the demo footer, in English", :aggregate_failures do
      get root_path

      expect(count('a.skip-link[href="#main"]')).to eq(1)
      expect(count("main#main")).to eq(1)
      expect(response.body).to include("PreVisit is a portfolio demo with fake data. The AI summary never gives a diagnosis.")
    end

    it "has the footer in Vietnamese under /vi" do
      get root_path(locale: :vi)

      expect(response.body).to include("PreVisit là bản demo cho portfolio, dữ liệu giả. Tóm tắt AI không bao giờ đưa ra chẩn đoán.")
    end

    it "uses the self-hosted Be Vietnam Pro font, not Google Fonts", :aggregate_failures do
      get root_path

      expect(response.body).not_to include("fonts.googleapis.com")
      fonts_css = Rails.application.assets.load_path.find("fonts.css")
      expect(fonts_css).to be_present
      expect(fonts_css.content).to include("be-vietnam-pro-vietnamese-400-normal.woff2")
    end
  end

  describe "flash messages" do
    it "shows a flash once, from the layout" do
      post session_path, params: { email_address: "nobody@example.com", password: "wrong-password" }
      follow_redirect!

      expect(count('[role="alert"]')).to eq(1)
    end
  end

  describe "header" do
    context "when signed out" do
      it "offers sign in and sign up, and no sign out", :aggregate_failures do
        get root_path

        expect(count(%(header a[href="#{new_session_path}"]))).to be >= 1
        expect(count(%(header a[href="#{new_registration_path}"]))).to be >= 1
        expect(response.body).not_to include("Sign out")
      end
    end

    context "when signed in" do
      # TEST FIXTURE ONLY — not a real secret
      before do
        create(:user, email_address: "an.nguyen@example.com", password: "password123")
        post session_path, params: { email_address: "an.nguyen@example.com", password: "password123" }
      end

      it "shows the account and puts Sign out in the phone menu too", :aggregate_failures do
        get root_path

        expect(response.body).to include("an.nguyen@example.com")
        expect(count(%(header form[action="#{session_path}"]))).to eq(2)
        expect(count(%(header details.phone-menu form[action="#{session_path}"]))).to eq(1)
      end
    end
  end

  describe "forms" do
    it "labels every field on the sign-in page", :aggregate_failures do
      get new_session_path

      expect(count('label[for="email_address"]')).to eq(1)
      expect(count('label[for="password"]')).to eq(1)
    end

    it "links a sign-up field error to its field" do
      # TEST FIXTURE ONLY — not a real secret
      post registration_path, params: { user: { email_address: "new@example.com", password: "short", password_confirmation: "short" } }

      expect(count('input#user_password[aria-invalid="true"][aria-describedby="user_password_error"]')).to eq(1)
    end

    it "shows only the error, as a full sentence, when the password breaks the rule (no repeated hint)", :aggregate_failures do
      # TEST FIXTURE ONLY — not a real secret
      post registration_path(locale: :vi), params: { user: { email_address: "new@example.com", password: "short", password_confirmation: "short" } }

      expect(Nokogiri::HTML(response.body).at_css("p#user_password_error")&.text).to eq("Mật khẩu quá ngắn (tối thiểu 8 ký tự)")
      expect(count("p#user_password_hint")).to eq(0)
      expect(response.body).to include("Vui lòng sửa 1 ô bên dưới.")
    end

    it "shows the password rule as a hint under the field, not as a placeholder", :aggregate_failures do
      get new_registration_path(locale: :vi)

      expect(count("p#user_password_hint")).to eq(1)
      expect(count('input#user_password[aria-describedby="user_password_hint"]')).to eq(1)
      expect(count("input#user_password[placeholder]")).to eq(0)
      expect(response.body).to include("Ít nhất 8 ký tự")
    end
  end

  describe "account name in the header" do
    # TEST FIXTURE ONLY — not a real secret
    def sign_in_as(user)
      post session_path, params: { email_address: user.email_address, password: "password123" }
      get root_path
    end

    it "shows a doctor's display name instead of the email", :aggregate_failures do
      doctor = create(:user, :doctor, email_address: "doctor1@example.com", password: "password123")
      create(:doctor_profile, user: doctor, display_name: "Dr. Lan Pham (demo)")
      sign_in_as(doctor)

      expect(Nokogiri::HTML(response.body).css("header").text).to include("Dr. Lan Pham (demo)")
      expect(Nokogiri::HTML(response.body).css("header").text).not_to include("doctor1@example.com")
    end

    it "shows a patient's email" do
      sign_in_as(create(:user, email_address: "an.nguyen@example.com", password: "password123"))

      expect(Nokogiri::HTML(response.body).css("header").text).to include("an.nguyen@example.com")
    end
  end

  describe "language links" do
    it "mark the language of the page they open with lang and hreflang" do
      get root_path

      expect(count('header a[lang="vi"][hreflang="vi"]')).to be >= 1
    end
  end
end
