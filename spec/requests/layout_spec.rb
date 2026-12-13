require "rails_helper"

RSpec.describe "Layout", type: :request do
  # Counts elements in the page, without a browser.
  def count(selector)
    Nokogiri::HTML(response.body).css(selector).size
  end

  describe "every page" do
    it "has a skip link to the main content and the BR-060 demo footer, in English", :aggregate_failures do
      get root_path

      expect(count('a.skip-link[href="#main"]')).to eq(1)
      expect(count("main#main")).to eq(1)
      expect(response.body).to include("PreVisit is a portfolio demo with fake data. The AI summary never gives a diagnosis.")
    end

    it "has the BR-060 demo footer in Vietnamese under /vi" do
      get root_path(locale: :vi)

      expect(response.body).to include("PreVisit là bản demo, dùng dữ liệu giả. Bản tóm tắt AI không đưa ra chẩn đoán.")
    end

    it "has the fake clinic contact in the footer, the phone as a tel: link and the address marked Vietnamese",
       :aggregate_failures do
      get root_path(locale: :vi)
      contact = Nokogiri::HTML(response.body).at_css("footer address")
      expect(contact.text).to eq("[DEMO] Phòng khám PreVisit · 028 0000 0000 · 1 Đường Mẫu, Phường Sài Gòn, TP. Hồ Chí Minh")
      expect(contact.at_css('a[href="tel:+842800000000"]').text).to eq("028 0000 0000")

      get root_path(locale: :en)
      contact = Nokogiri::HTML(response.body).at_css("footer address")
      expect(contact.text).to start_with("[DEMO] PreVisit Clinic · 028 0000 0000 · ")
      expect(contact.at_css('span[lang="vi"]').text).to eq("1 Đường Mẫu, Phường Sài Gòn, TP. Hồ Chí Minh")
    end

    it "links to the privacy page from the footer, in the page's language", :aggregate_failures do
      get root_path(locale: :en)
      expect(Nokogiri::HTML(response.body).at_css('footer a[href="/en/privacy"]').text).to eq("Privacy")

      get new_session_path(locale: :vi)
      expect(Nokogiri::HTML(response.body).at_css('footer a[href="/vi/privacy"]').text).to eq("Quyền riêng tư")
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
    it "shows a flash once, inside the form column on a form page", :aggregate_failures do
      post session_path, params: { email_address: "nobody@example.com", password: "wrong-password" }

      expect(count('[role="alert"]')).to eq(1)
      expect(count(".page-column #flash-alert")).to eq(1)
    end

    it "shows a flash from a redirect inside the form column too" do
      get confirmation_path("not-a-real-token")
      follow_redirect!

      expect(count(".page-column #flash-alert")).to eq(1)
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
        create(:user, email_address: "an.nguyen@example.com", password: "fixture-pass-123")
        post session_path, params: { email_address: "an.nguyen@example.com", password: "fixture-pass-123" }
      end

      it "shows the account and puts Sign out in the phone menu too", :aggregate_failures do
        get root_path

        expect(response.body).to include("an.nguyen@example.com")
        expect(count(%(header form[action="#{session_path}"]))).to eq(2)
        expect(count(%(header details.phone-menu form[action="#{session_path}"]))).to eq(1)
      end

      it "offers a patient \"Book a visit\", marked as the current page on the booking page", :aggregate_failures do
        get root_path
        expect(count(%(header a[href="#{book_path}"]))).to eq(2) # desktop and phone menu
        expect(count(%(header a[href="#{book_path}"][aria-current]))).to eq(0)

        get book_path
        expect(count(%(header a[href="#{book_path}"][aria-current="page"]))).to eq(2)
      end
    end

    context "when a doctor is signed in" do
      # TEST FIXTURE ONLY — not a real secret
      before do
        doctor = create(:user, :doctor, password: "fixture-pass-123")
        post session_path, params: { email_address: doctor.email_address, password: "fixture-pass-123" }
      end

      it "does not offer \"Book a visit\"" do
        get root_path

        expect(count(%(header a[href="#{book_path}"]))).to eq(0)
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

      expect(Nokogiri::HTML(response.body).at_css("p#user_password_error")&.text).to eq("Mật khẩu cần ít nhất 8 ký tự.")
      expect(count("p#user_password_hint")).to eq(0)
      expect(response.body).to include("Vui lòng kiểm tra lại thông tin bên dưới.")
    end

    it "shows the password rule as a hint under the field, not as a placeholder", :aggregate_failures do
      get new_registration_path(locale: :vi)

      expect(count("p#user_password_hint")).to eq(1)
      expect(count('input#user_password[aria-describedby="user_password_hint"]')).to eq(1)
      expect(count("input#user_password[placeholder]")).to eq(0)
      expect(response.body).to include("Ít nhất 8 ký tự")
    end
  end

  describe "BR-070: sign-up error messages are full sentences written for each field" do
    # TEST FIXTURE ONLY — not a real secret
    def sign_up(locale, password_confirmation:, email: "new@example.com")
      post registration_path(locale: locale),
           params: { user: { email_address: email, password: "fixture-pass-123", password_confirmation: password_confirmation } }
    end

    def error_for(attribute)
      Nokogiri::HTML(response.body).at_css("p#user_#{attribute}_error")&.text
    end

    it "says the passwords don't match, in English and Vietnamese", :aggregate_failures do
      sign_up(:en, password_confirmation: "different123")
      expect(error_for(:password_confirmation)).to eq("Passwords don't match. Please enter both again.")

      sign_up(:vi, password_confirmation: "different123")
      expect(error_for(:password_confirmation)).to eq("Mật khẩu nhập lại không khớp. Vui lòng nhập lại cả hai ô.")
    end

    it "asks for the email when it is missing", :aggregate_failures do
      sign_up(:vi, password_confirmation: "fixture-pass-123", email: "")
      expect(error_for(:email_address)).to eq("Vui lòng nhập email.")
    end

    it "explains a password over bcrypt's 72-byte limit, even when it has fewer than 72 Vietnamese characters" do
      # 25 characters, 75 bytes: "ậ" takes 3 bytes in UTF-8. The browser's maxlength="72" counts characters.
      long = "ậ" * 25
      post registration_path(locale: :vi), params: { user: { email_address: "new@example.com", password: long, password_confirmation: long } }

      expect(error_for(:password)).to eq("Mật khẩu quá dài. Bạn hãy chọn mật khẩu ngắn hơn.")
    end

    it "labels the third field \"Repeat password\" with no placeholder", :aggregate_failures do
      get new_registration_path(locale: :vi)

      expect(Nokogiri::HTML(response.body).at_css('label[for="user_password_confirmation"]').text).to eq("Nhập lại mật khẩu")
      expect(count("input[placeholder]")).to eq(0)
    end
  end

  describe "account name in the header" do
    # TEST FIXTURE ONLY — not a real secret
    def sign_in_as(user)
      post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
      get root_path
    end

    it "shows a doctor's name with the title from the locale, instead of the email", :aggregate_failures do
      doctor = create(:user, :doctor, email_address: "doctor1@example.com", password: "fixture-pass-123")
      create(:doctor_profile, user: doctor, display_name: "Lan Pham (demo)")
      sign_in_as(doctor)

      expect(Nokogiri::HTML(response.body).css("header").text).to include("Dr. Lan Pham (demo)")
      expect(Nokogiri::HTML(response.body).css("header").text).not_to include("doctor1@example.com")

      get root_path(locale: :vi)
      expect(Nokogiri::HTML(response.body).css("header").text).to include("BS. Lan Pham (demo)")
    end

    it "shows a doctor's name and Sign out as before, with no account menu", :aggregate_failures do
      doctor = create(:user, :doctor, password: "fixture-pass-123")
      create(:doctor_profile, user: doctor, display_name: "Lan Pham (demo)")
      sign_in_as(doctor)

      expect(count("header details.account-menu")).to eq(0)
      expect(count(%(header form[action="#{session_path}"]))).to eq(2) # desktop and phone menu
    end
  end

  # M11: the header does not print a patient's full email. The behavior (Esc, a click outside) is in
  # spec/system/account_menu_spec.rb.
  describe "M11: the patient's account menu" do
    # TEST FIXTURE ONLY — not a real secret
    def sign_in_as(email, locale: :en)
      create(:user, email_address: email, password: "fixture-pass-123")
      post session_path, params: { email_address: email, password: "fixture-pass-123" }
      get root_path(locale: locale)
    end

    def header = Nokogiri::HTML(response.body).at_css("header")
    def summary = header.at_css("details.account-menu > summary")

    it "shows the first letter and the part before \"@\" on the button, never the full email", :aggregate_failures do
      sign_in_as("an.nguyen@example.com")

      expect(summary.at_css("[aria-hidden='true']").text.strip).to eq("A")
      expect(summary.text.squish).to eq("A an.nguyen")
      expect(summary.text).not_to include("@")
    end

    it "gives the button an accessible name with the full email, in English and Vietnamese", :aggregate_failures do
      sign_in_as("an.nguyen@example.com")
      expect(summary["aria-label"]).to eq("Account menu: an.nguyen@example.com")

      get root_path(locale: :vi)
      expect(summary["aria-label"]).to eq("Menu tài khoản: an.nguyen@example.com")
    end

    it "puts the full email and Sign out inside the menu", :aggregate_failures do
      sign_in_as("an.nguyen@example.com")
      panel = header.at_css("details.account-menu > div")

      expect(panel.text).to include("an.nguyen@example.com")
      expect(panel.at_css(%(form[action="#{session_path}"] button)).text).to eq("Sign out")
    end

    it "shows the same account block in the phone menu: letter, short name, full email, Sign out", :aggregate_failures do
      sign_in_as("an.nguyen@example.com", locale: :vi)
      block = header.at_css("details.phone-menu .account-block")

      expect(block.at_css("[aria-hidden='true']").text.strip).to eq("A")
      expect(block.text).to include("an.nguyen", "an.nguyen@example.com", "Đang đăng nhập:")
      expect(count(%(header details.phone-menu form[action="#{session_path(locale: :vi)}"]))).to eq(1)
    end

    it "BR-065: shows the display name instead, with its first letter, and names it in the accessible name",
       :aggregate_failures do
      sign_in_as("an.nguyen@example.com")
      User.find_by!(email_address: "an.nguyen@example.com").update!(display_name: "Ánh <b>")
      get root_path(locale: :vi)

      expect(summary.text.squish).to eq("Á Ánh <b>") # escaped: the text, not a tag
      expect(summary["aria-label"]).to eq("Menu tài khoản: Ánh <b> (an.nguyen@example.com)")
      expect(header.at_css(".account-block").text).to include("Ánh <b>", "an.nguyen@example.com")
    end

    it "M12: links to the Account page from both menus, marked as the current page there", :aggregate_failures do
      sign_in_as("an.nguyen@example.com")
      expect(count(%(header a[href="#{account_path(locale: :en)}"]))).to eq(2)
      expect(header.at_css(%(details.account-menu a[href="#{account_path(locale: :en)}"])).text).to eq("Account")

      get account_path(locale: :en)
      expect(count(%(header a[href="#{account_path(locale: :en)}"][aria-current="page"]))).to eq(2)
    end

    it "takes the first letter or digit, as a capital, after any punctuation" do
      sign_in_as("_minh.le@example.com")

      expect(summary.at_css("[aria-hidden='true']").text.strip).to eq("M")
    end
  end

  describe "phone menu button" do
    it "takes its aria-label from the locale file, in each language", :aggregate_failures do
      %i[en vi].each do |locale|
        get root_path(locale: locale)

        expect(Nokogiri::HTML(response.body).at_css("details.phone-menu summary")["aria-label"])
          .to eq(I18n.t("layout.menu", locale: locale))
      end
    end
  end

  describe "language links" do
    it "mark the language of the page they open with lang and hreflang" do
      get root_path

      expect(count('header a[lang="vi"][hreflang="vi"]')).to be >= 1
    end
  end
end
