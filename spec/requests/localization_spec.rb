require "rails_helper"

RSpec.describe "Localization", type: :request do
  describe "BR-071: the locale comes from the URL" do
    context "when the URL starts with /vi" do
      it "shows the page in Vietnamese", :aggregate_failures do
        get new_session_path(locale: :vi)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('<html lang="vi">')
        expect(response.body).to include("Đăng nhập")
        expect(response.body).not_to include("Sign in")
      end
    end

    context "when the URL has no locale and the browser prefers Vietnamese" do
      it "redirects to the same page under /vi" do
        get "/", headers: { "Accept-Language" => "vi" }

        expect(response).to redirect_to("/vi")
      end
    end

    context "when the URL has an unknown locale" do
      it "returns 404" do
        get "/xx/session/new"

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
