require "rails_helper"

# PRD F-08, trimmed (v1.0 M8): only the home page, sign in and sign up may be indexed, each with its own title,
# description and basic Open Graph tags; every other page says noindex. Absolute URLs come from config.x.app_url,
# never from the request's Host header.
RSpec.describe "Search engines and sharing", type: :request do
  def doc = Nokogiri::HTML(response.body)
  def meta(name) = doc.at_css(%(meta[name="#{name}"]))&.[]("content")
  def og(property) = doc.at_css(%(meta[property="og:#{property}"]))&.[]("content")

  let(:app_url) { Rails.configuration.x.app_url.to_s.chomp("/") }

  describe "F-08: the three pages that may be indexed" do
    pages = {
      home: {
        path: ->(locale) { "/#{locale}" },
        en: [ "PreVisit · Book a visit, send your symptoms first",
              "A portfolio demo with fake data: book a 30-minute visit, answer a short symptom form, and the doctor reads a short AI summary first. The AI never gives a diagnosis." ],
        vi: [ "PreVisit · Đặt lịch khám, gửi triệu chứng trước",
              "Bản demo cho portfolio, dùng dữ liệu giả: đặt lịch khám 30 phút, trả lời một phiếu triệu chứng ngắn, và bác sĩ đọc bản tóm tắt AI ngắn trước khi khám. AI không bao giờ đưa ra chẩn đoán." ]
      },
      sign_in: {
        path: ->(locale) { "/#{locale}/session/new" },
        en: [ "Sign in · PreVisit", "Sign in to book a visit or see your appointments. A portfolio demo with fake data." ],
        vi: [ "Đăng nhập · PreVisit", "Đăng nhập để đặt lịch khám hoặc xem lịch hẹn của bạn. Bản demo cho portfolio, dùng dữ liệu giả." ]
      },
      sign_up: {
        path: ->(locale) { "/#{locale}/registration/new" },
        en: [ "Create a patient account · PreVisit",
              "Create a patient account to try booking a visit. A portfolio demo: all data is deleted every night." ],
        vi: [ "Tạo tài khoản bệnh nhân · PreVisit",
              "Tạo tài khoản bệnh nhân để thử đặt lịch khám. Bản demo cho portfolio: mọi dữ liệu bị xoá mỗi đêm." ]
      }
    }

    pages.each do |page, spec|
      %i[en vi].each do |locale|
        it "#{page} (#{locale}): no noindex, its own title and description, and Open Graph tags", :aggregate_failures do
          get spec[:path].call(locale)
          title, description = spec[locale]

          expect(response).to have_http_status(:ok)
          expect(doc.css('meta[name="robots"]')).to be_empty
          expect(doc.at_css("title").text).to eq(title)
          expect(meta("description")).to eq(description)
          expect(og("title")).to eq(title)
          expect(og("description")).to eq(description)
          expect(og("type")).to eq("website")
          expect(og("site_name")).to eq("PreVisit")
          expect(og("locale")).to eq(locale == :en ? "en_US" : "vi_VN")
          expect(og("url")).to eq("#{app_url}#{spec[:path].call(locale)}")
          expect(og("image")).to eq("#{app_url}/icon.png")
          expect(og("image:width")).to eq("512")
          expect(og("image:height")).to eq("512")
          expect(og("image:alt")).to eq(I18n.t("seo.image_alt", locale: locale))
        end
      end
    end

    it "builds og:url without the query string" do
      get "/en/session/new", params: { utm_source: "linkedin" }

      expect(og("url")).to eq("#{app_url}/en/session/new")
    end

    # A forged Host header must not choose the address in the share card (F-08: "never from request.base_url").
    it "takes absolute URLs from config.x.app_url, never from the request's Host header", :aggregate_failures do
      host! "evil.example"
      get "/en"

      expect(og("url")).to eq("#{app_url}/en")
      expect(og("image")).to eq("#{app_url}/icon.png")
      expect(response.body).not_to include("evil.example")
    end

    it "lists exactly these three pages" do
      expect(SearchIndexing::ALLOWLIST.keys).to contain_exactly("home#index", "sessions#new", "registrations#new")
    end
  end

  describe "F-08: every other page says noindex, and has no Open Graph tags" do
    def expect_noindex
      expect(meta("robots")).to eq("noindex")
      expect(doc.css('meta[property^="og:"]')).to be_empty
    end

    # TEST FIXTURE ONLY — not a real secret
    def sign_in_as(user)
      post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
    end

    it "the public pages outside the allowlist: privacy, check your email, forgot password", :aggregate_failures do
      [ privacy_path(locale: :en), check_email_registration_path(locale: :vi), new_password_path(locale: :en) ].each do |path|
        get path
        expect(response).to have_http_status(:ok), path
        expect_noindex
      end
    end

    it "the pages with a token: password reset and email confirmation", :aggregate_failures do
      user = create(:user, :unconfirmed)

      get edit_password_path(user.password_reset_token, locale: :en)
      expect(response).to have_http_status(:ok)
      expect_noindex

      get confirmation_path(user.generate_token_for(:email_confirmation), locale: :vi)
      expect(response).to have_http_status(:ok)
      expect_noindex
    end

    it "sign in sent with a wrong password (sessions#create renders the form again)", :aggregate_failures do
      post session_path(locale: :en), params: { email_address: "nobody@example.com", password: "wrong-password" }

      expect(response).to have_http_status(:unprocessable_content)
      expect_noindex
    end

    it "the patient's pages: Book, My appointments and Account",
       :aggregate_failures do
      sign_in_as(create(:user))

      [ book_path(locale: :en), appointments_path(locale: :en), account_path(locale: :vi) ].each do |path|
        get path
        expect(response).to have_http_status(:ok), path
        expect_noindex
      end
    end

    it "the doctor's Schedule page" do
      sign_in_as(create(:user, :doctor))
      get availability_slots_path(locale: :en)

      expect_noindex
    end
  end
end
