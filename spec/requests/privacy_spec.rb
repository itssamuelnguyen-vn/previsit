require "rails_helper"

# The short privacy page (v1.0 M9). Public, in English and Vietnamese, linked from every page's footer.
RSpec.describe "Privacy page", type: :request do
  def page = Nokogiri::HTML(response.body)

  describe "GET /privacy" do
    it "is open to a visitor who is not signed in, in English", :aggregate_failures do
      get privacy_path

      expect(response).to have_http_status(:ok)
      expect(page.at_css("h1").text).to eq("Privacy")
      expect(page.at_css("title").text).to include("Privacy")
    end

    it "is in Vietnamese under /vi" do
      get privacy_path(locale: :vi)

      expect(page.at_css("h1").text).to eq("Quyền riêng tư")
    end

    it "is open to a signed-in patient too, with the header still showing the account" do
      user = create(:user, email_address: "an.nguyen@example.com")
      post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }

      get privacy_path
      expect(response.body).to include("Signed in as")
    end
  end

  # The page must say what really happens, so the names on it are checked against what the app does.
  describe "BR-063: it names the two cookies the app really sets" do
    it "names the session cookie every visitor gets on the first page", :aggregate_failures do
      get privacy_path

      expect(page.at_css("#cookie-session code").text).to eq("_previsit_session")
      expect(response.cookies.keys).to include("_previsit_session")
    end

    it "names the sign-in cookie set when a user signs in", :aggregate_failures do
      user = create(:user, email_address: "an.nguyen@example.com")
      post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
      expect(response.cookies.keys).to include("session_id")

      get privacy_path
      expect(page.at_css("#cookie-sign-in code").text).to eq("session_id")
    end
  end

  describe "who processes the data, and for how long" do
    it "names where each service processes it, and the nightly reset (BR-064)", :aggregate_failures do
      get privacy_path
      text = page.at_css("main").text

      expect(text).to include("Render runs the app and Neon stores the database, both in Singapore.")
      expect(text).to include("from its Tokyo region")
      expect(text).to include("Google processes the AI summary")
      expect(text).to include("deleted every night at about 3:00 (Vietnam time)")
      # How long each service keeps what it got, from its own documentation (PR #72 lists the sources).
      expect(text).to include("kept by Render for 7 days")
      expect(text).to include("keeps a record of each email it sent for 30 days")
      expect(text).to include("Neon can still restore deleted data for up to 6 hours")
    end

    it "says that the IP address and the browser are kept with each sign-in" do
      get privacy_path

      expect(page.at_css("main").text).to include("the name of your browser (user agent) and your IP address")
    end

    it "points questions to the project's GitHub issues" do
      get privacy_path

      expect(page.at_css('main a[href="https://github.com/itssamuelnguyen-vn/previsit/issues"]').text)
        .to eq("Open an issue on GitHub")
    end
  end
end
