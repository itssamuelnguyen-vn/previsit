require "rails_helper"

RSpec.describe "Security headers", type: :request do
  def csp = response.headers["Content-Security-Policy"]

  def header_nonce(directive)
    csp[/#{directive} [^;]*'nonce-([^']*)'/, 1]
  end

  def page = Nokogiri::HTML(response.body)

  describe "Content-Security-Policy" do
    it "is enforced, allows only this site, and blocks frames, plugins and forms to other sites", :aggregate_failures do
      get root_path(locale: :en)

      expect(response.headers).not_to have_key("Content-Security-Policy-Report-Only")
      expect(csp).to include("default-src 'self'", "font-src 'self'", "img-src 'self'", "object-src 'none'",
        "base-uri 'self'", "form-action 'self'", "frame-ancestors 'none'")
      expect(csp).not_to include("unsafe-inline", "unsafe-eval", "https:", "*")
    end

    # The Rails default nonce (the session id) is empty until something writes to the session, and 'nonce-' would
    # block the importmap on a first visit. The nonce is now made and kept in the session (owner's choice).
    describe "nonce on a first visit with no cookie" do
      it "is not empty, and the header, the importmap scripts and the csp-nonce meta tag carry the same one",
        :aggregate_failures do
        get root_path(locale: :vi)

        nonce = header_nonce("script-src")
        expect(nonce).to be_present
        expect(header_nonce("style-src")).to eq(nonce)
        expect(page.at_css('meta[name="csp-nonce"]')["content"]).to eq(nonce)
        scripts = page.css("script")
        expect(scripts.map { |script| script["nonce"] }).to all(eq(nonce))
        expect(scripts.map { |script| script["type"] }).to include("importmap", "module")
      end

      it "BR-063: sets the session cookie on the first page, so the next pages keep the same nonce", :aggregate_failures do
        get root_path(locale: :vi)
        first_nonce = header_nonce("script-src")
        expect(response.headers["Set-Cookie"]).to include("_previsit_session")

        get new_session_path(locale: :vi)
        expect(header_nonce("script-src")).to eq(first_nonce)

        get root_path(locale: :en)
        expect(header_nonce("script-src")).to eq(first_nonce)
      end
    end

    it "gives another visitor another nonce", :aggregate_failures do
      get root_path(locale: :en)
      first_nonce = header_nonce("script-src")

      cookies.delete("_previsit_session")
      get root_path(locale: :en)

      expect(header_nonce("script-src")).to be_present
      expect(header_nonce("script-src")).not_to eq(first_nonce)
    end
  end
end
