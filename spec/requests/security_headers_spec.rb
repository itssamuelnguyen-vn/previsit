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
