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

  describe "static error pages (public/*.html)" do
    context "when the app renders them, as in production (no detailed exceptions)" do
      around do |example|
        env_config = Rails.application.env_config
        saved = env_config.slice("action_dispatch.show_exceptions", "action_dispatch.show_detailed_exceptions")
        env_config.merge!("action_dispatch.show_exceptions" => :all, "action_dispatch.show_detailed_exceptions" => false)
        example.run
      ensure
        env_config.merge!(saved)
      end

      # ShowExceptions is outside the CSP middleware: a page opened directly has no CSP, so its <style> works.
      it "sends 404, 422 and 500 with no CSP header", :aggregate_failures do
        get "/en/no-such-page"
        expect([ response.status, csp ]).to eq([ 404, nil ])

        { ActionController::InvalidAuthenticityToken => 422, RuntimeError => 500 }.each do |error, status|
          allow_any_instance_of(HomeController).to receive(:index).and_raise(error)
          get root_path(locale: :en)
          expect([ response.status, csp ]).to eq([ status, nil ])
        end
      end
    end

    # A Turbo visit or form that gets an error response shows the error page inside the current document, under that
    # document's CSP (Turbo's ErrorRenderer). Without these hashes the page would be shown with no styles.
    it "allows the inline <style> of every error page by its SHA-256 on every page" do
      get root_path(locale: :en)

      styles = Rails.public_path.glob("*.html").flat_map { |page| page.read.scan(%r{<style>(.*?)</style>}m).flatten }
      expect(styles.size).to eq(Rails.public_path.glob("*.html").size) # one <style> per page, all found
      expect(csp[/style-src [^;]*/]).to include(*styles.map { |css| "'sha256-#{Digest::SHA256.base64digest(css)}'" })
    end
  end

  # Health data must not come back from a cache after sign out: "Back" must ask the server again.
  describe "caching of signed-in pages" do
    let(:doctor) { create(:doctor_profile).user }
    let(:appointment) { create(:appointment, availability_slot: create(:availability_slot, doctor: doctor)) }

    before { create(:intake_form, appointment: appointment) }

    def sign_in_as(user)
      post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
    end

    def turbo_no_cache? = page.at_css('meta[name="turbo-cache-control"][content="no-cache"]').present?

    it "sends no-store and Turbo's no-cache on the patient's pages with health data", :aggregate_failures do
      sign_in_as(appointment.patient)

      [ appointments_path, appointment_intake_form_path(appointment), root_path ].each do |path|
        get path
        expect(response).to have_http_status(:ok)
        expect(response.headers["Cache-Control"]).to eq("no-store"), path
        expect(turbo_no_cache?).to be(true), path
      end
    end

    it "sends no-store and Turbo's no-cache on the doctor's pages", :aggregate_failures do
      sign_in_as(doctor)

      [ availability_slots_path, schedule_appointment_path(appointment) ].each do |path|
        get path
        expect(response).to have_http_status(:ok)
        expect(response.headers["Cache-Control"]).to eq("no-store"), path
        expect(turbo_no_cache?).to be(true), path
      end
    end

    it "leaves public pages to the normal cache rules for a signed-out visitor", :aggregate_failures do
      [ root_path, new_session_path ].each do |path|
        get path
        expect(response.headers["Cache-Control"]).not_to include("no-store"), path
        expect(turbo_no_cache?).to be(false), path
      end
    end
  end
end
