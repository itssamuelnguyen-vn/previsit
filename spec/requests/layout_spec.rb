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
  end
end
