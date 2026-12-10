require "rails_helper"

# One-click demo sign in (owner's plan, 2026-12-10): POST /demo_login/patient or /demo_login/doctor signs in the seeded
# demo account, only when the DEMO_LOGIN flag is on. Off, the route does not exist (404) and no button is shown.
RSpec.describe "Demo sign in", type: :request do
  def html = Nokogiri::HTML(response.body)
  def demo_buttons = html.css("form[action*='/demo_login/']")

  # The flag is read per request by the route's constraint, so a spec can turn it on and off without reloading routes.
  def with_demo_login(enabled)
    original = Rails.configuration.x.demo_login
    Rails.configuration.x.demo_login = enabled
    yield
  ensure
    Rails.configuration.x.demo_login = original
  end

  describe "the flag's defaults (config/application.rb)" do
    def enabled?(env, value) = Previsit::Application.demo_login_enabled?(env, value)

    it "is on in development unless DEMO_LOGIN says otherwise", :aggregate_failures do
      expect(enabled?("development", nil)).to be(true)
      expect(enabled?("development", "0")).to be(false)
    end

    it "is off in test and production unless DEMO_LOGIN=1", :aggregate_failures do
      expect(enabled?("test", nil)).to be(false)
      expect(enabled?("production", nil)).to be(false)
      expect(enabled?("production", "yes")).to be(false)
      expect(enabled?("production", "1")).to be(true)
    end

    it "is off in this test run" do
      expect(Rails.configuration.x.demo_login).to be(false)
    end
  end

  context "when the flag is off (production by default)" do
    around { |example| with_demo_login(false) { example.run } }

    it "has no route: a POST is a 404 and signs nobody in", :aggregate_failures do
      create(:user, email_address: "patient1@example.com")
      post "/en/demo_login/patient"

      expect(response).to have_http_status(:not_found)
      expect(cookies[:session_id]).to be_blank
    end

    # The route itself is absent, not only refused by the controller (which also refuses, as a second layer).
    it "does not route /demo_login at all" do
      expect { Rails.application.routes.recognize_path("/en/demo_login/patient", method: :post) }
        .to raise_error(ActionController::RoutingError)
    end

    it "keeps sign up as the main button on the home page" do
      get root_path

      expect(html.at_css("main a[href='#{new_registration_path}'].btn")["class"]).to include("btn-primary")
    end

    it "shows no demo button on the home page or the sign-in page", :aggregate_failures do
      get root_path
      expect(demo_buttons).to be_empty

      get new_session_path
      expect(demo_buttons).to be_empty
    end
  end

  context "when the flag is on" do
    around { |example| with_demo_login(true) { example.run } }

    let!(:patient) { create(:user, email_address: "patient1@example.com") }
    let!(:doctor) { create(:user, :doctor, email_address: "doctor1@example.com") }

    it "shows both buttons on the home page and the sign-in page, in Vietnamese too", :aggregate_failures do
      get root_path
      expect(demo_buttons.map { it.text.squish }).to eq([ "Try as a patient", "Try as a doctor" ])

      get new_session_path(locale: :vi)
      expect(demo_buttons.map { it.text.squish }).to eq([ "Vào vai bệnh nhân", "Vào vai bác sĩ" ])
    end

    # Advisor's review: with the flag on, trying the app is the main action on the home page; signing up comes second.
    # The sign-in page keeps its form as the main action, so its demo buttons stay secondary.
    it "makes \"Try as a patient\" the main button on the home page, sign up second", :aggregate_failures do
      get root_path
      patient_button = demo_buttons.first.at_css("button, input[type=submit]")
      expect(patient_button["class"]).to include("btn-primary")
      expect(html.at_css("main a[href='#{new_registration_path}'].btn")["class"]).to include("btn-secondary")

      get new_session_path
      expect(demo_buttons.map { it.at_css("button, input[type=submit]")["class"] }).to all(include("btn-secondary"))
    end

    it "signs in the demo patient and opens their start page, My appointments", :aggregate_failures do
      post demo_login_path(role: "patient")

      expect(response).to redirect_to(appointments_url)
      follow_redirect!
      expect(response.body).to include("patient1@example.com")
    end

    it "signs in the demo doctor and opens the Schedule page" do
      post demo_login_path(role: "doctor")

      expect(response).to redirect_to(availability_slots_url)
    end

    it "only knows the two demo roles: anything else is a 404 and signs nobody in", :aggregate_failures do
      expect { post "/en/demo_login/admin" }.not_to change(Session, :count)
      expect(response).to have_http_status(:not_found)
    end

    # Advisor's review: the account comes from the fixed role only, never from the request. Whatever email or id is
    # sent, the session belongs to the seeded demo account; the other account gets no session.
    context "when the request names another account" do
      let!(:other_patient) { create(:user, email_address: "someone@example.com") }
      let!(:other_doctor) { create(:user, :doctor, email_address: "other.doctor@example.com") }

      def foreign_params(user)
        { email_address: user.email_address, user_id: user.id, id: user.id,
          user: { id: user.id, email_address: user.email_address }, session: { user_id: user.id } }
      end

      it "still signs in the demo patient, never the other patient", :aggregate_failures do
        post demo_login_path(role: "patient"), params: foreign_params(other_patient)

        expect(Session.last.user).to eq(patient)
        expect(other_patient.sessions).to be_empty
      end

      it "still signs in the demo doctor, never the other doctor", :aggregate_failures do
        post demo_login_path(role: "doctor"), params: foreign_params(other_doctor)

        expect(Session.last.user).to eq(doctor)
        expect(other_doctor.sessions).to be_empty
      end
    end

    # Advisor's report: locked out for about 9 minutes instead of 3. Rails' rate_limit is a fixed window: the first
    # request starts a 3-minute counter, and more requests while blocked must not push its end further away.
    it "blocks after 10 tries within 3 minutes, and more tries while blocked do not lengthen the block",
       :aggregate_failures do
      start = Time.zone.local(2026, 12, 8, 10, 0, 0)
      travel_to(start) { 10.times { post demo_login_path(role: "patient") } }
      expect(response).to redirect_to(appointments_url)

      [ 0, 60, 120, 170 ].each do |seconds|
        travel_to(start + seconds.seconds) { post demo_login_path(role: "patient") }
        expect(response).to redirect_to(new_session_url) # still blocked
      end

      travel_to(start + 3.minutes + 1.second) { post demo_login_path(role: "patient") }
      expect(response).to redirect_to(appointments_url)
    end

    it "routes /demo_login while on" do
      expect(Rails.application.routes.recognize_path("/en/demo_login/patient", method: :post))
        .to include(controller: "demo_sessions", action: "create", role: "patient")
    end

    it "does not sign in with a GET (a link could be followed without a click)" do
      get "/en/demo_login/patient"

      expect(response).to have_http_status(:not_found)
    end

    it "says so when the demo accounts are not seeded, instead of failing", :aggregate_failures do
      patient.sessions.delete_all
      Appointment.delete_all
      patient.destroy!
      post demo_login_path(role: "patient")

      expect(response).to redirect_to(new_session_path)
      follow_redirect!
      expect(html.at_css("#flash-alert").text).to eq("The demo accounts are not set up yet.")
    end
  end
end
