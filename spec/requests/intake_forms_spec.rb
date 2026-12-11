require "rails_helper"

# The intake form page: GET new, POST create (send once), GET show (read it back).
# The rules of sending are tested in spec/models/intake_form_spec.rb (.submit).
RSpec.describe "Intake forms", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
  end

  def html = Nokogiri::HTML(response.body)
  def at(day, hour, min = 0) = Time.zone.local(2026, 12, day, hour, min)

  # Tuesday 8 Dec 2026, 10:00 in Vietnam.
  before { travel_to at(8, 10) }

  let(:patient) { create(:user, password: "fixture-pass-123") }
  let(:lan) { create(:doctor_profile, display_name: "Lan Pham (demo)", specialty: "general_practice").user }
  let(:appointment) do
    create(:appointment, patient: patient, availability_slot: create(:availability_slot, doctor: lan, starts_at: at(9, 9, 30)))
  end
  let(:answers) { { main_symptom: "Dry cough at night", symptom_start: "4_7_days", severity: "4", allergies: "Penicillin" } }

  def send_form(locale: :en, **extra)
    post appointment_intake_form_path(appointment, locale: locale), params: { intake_form: answers.merge(extra) }
  end

  describe "GET new" do
    it "sends a signed-out visitor to sign in" do
      get new_appointment_intake_form_path(appointment)

      expect(response).to redirect_to(new_session_path)
    end

    context "when the patient opens it" do
      before { sign_in_as(patient) }

      it "shows the form for this appointment, with every field of BR-041", :aggregate_failures do
        get new_appointment_intake_form_path(appointment)

        expect(response).to have_http_status(:ok)
        expect(html.at_css(".page-sub").text).to include("Dr. Lan Pham (demo)", "09:30")
        %w[main_symptom symptom_start current_medicines allergies other_notes].each do |field|
          expect(html.at_css("label[for='intake_form_#{field}']")).to be_present
        end
        expect(html.css("fieldset input[type=radio][name='intake_form[severity]']").size).to eq(10)
        expect(html.css("#intake_form_symptom_start option").map { it["value"] }.compact_blank).to eq(IntakeForm::SYMPTOM_STARTS)
      end

      # PR D (owner's choice, 2026-12-11): the story field comes right after the severity, before the medicines.
      it "asks for the story \"In your own words (optional)\" right after the severity", :aggregate_failures do
        get new_appointment_intake_form_path(appointment)

        expect(html.at_css("label[for='intake_form_other_notes']").text).to eq("In your own words (optional)")
        expect(html.at_css("#other_notes_hint").text).to include("what makes it better or worse", "1000 characters")
        order = html.css("fieldset legend, label[for='intake_form_other_notes'], label[for='intake_form_current_medicines']")
                    .map { it.text.strip }
        expect(order).to eq([ "How bad is it (1–10) *", "In your own words (optional)", "Current medicines" ])
      end

      it "asks for the story in Vietnamese under /vi" do
        get new_appointment_intake_form_path(appointment, locale: :vi)

        expect(html.at_css("label[for='intake_form_other_notes']").text).to eq("Kể thêm bằng lời của bạn (không bắt buộc)")
      end

      it "BR-062: warns that this is a demo and real health information must not be entered" do
        get new_appointment_intake_form_path(appointment)

        expect(html.at_css("#demo-notice").text).to include("This is a demo. Do not enter real health information.")
      end

      it "BR-042: says the form will be late when the visit is less than 1 hour away", :aggregate_failures do
        get new_appointment_intake_form_path(appointment)
        expect(html.at_css("#late-notice")).to be_nil

        soon = create(:appointment, patient: patient, availability_slot: create(:availability_slot, doctor: lan, starts_at: at(8, 10, 30)))
        get new_appointment_intake_form_path(soon)
        expect(html.at_css("#late-notice").text).to include("less than 1 hour before the visit")
      end

      it "goes to the sent form when it was already sent" do
        create(:intake_form, appointment: appointment)
        get new_appointment_intake_form_path(appointment)

        expect(response).to redirect_to(appointment_intake_form_path(appointment))
      end

      it "BR-043: sends the patient back when it is too late to send", :aggregate_failures do
        travel_to at(9, 9, 25)
        get new_appointment_intake_form_path(appointment)

        expect(response).to redirect_to(appointments_path)
        follow_redirect!
        expect(html.at_css("#flash-alert").text).to eq("It is too late to send the form: the visit starts in less than 10 minutes.")
      end

      it "is in Vietnamese under /vi, the demo notice included", :aggregate_failures do
        get new_appointment_intake_form_path(appointment, locale: :vi)

        expect(html.at_css("h1").text).to eq("Phiếu khám trước")
        expect(html.at_css("#demo-notice").text).to include("Đây là bản demo. Đừng nhập thông tin sức khoẻ thật.")
      end
    end

    it "BR-003: gives 404 to another patient" do
      sign_in_as(create(:user, password: "fixture-pass-123"))
      get new_appointment_intake_form_path(appointment)

      expect(response).to have_http_status(:not_found)
    end

    it "gives 404 to a doctor, even the appointment's own (doctors read it on their page, v0.2 PR 3)" do
      lan.update!(password: "fixture-pass-123")
      sign_in_as(lan)
      get new_appointment_intake_form_path(appointment)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST create" do
    context "when the patient sends it" do
      before { sign_in_as(patient) }

      it "saves the form with the page's language and shows it", :aggregate_failures do
        expect { send_form(locale: :vi) }.to change(IntakeForm, :count).by(1)

        expect(appointment.reload.intake_form).to have_attributes(locale: "vi", main_symptom: "Dry cough at night", severity: 4)
        expect(response).to redirect_to(appointment_intake_form_path(appointment, locale: :vi))
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to eq("Đã gửi phiếu khám. Bác sĩ sẽ đọc phiếu trước buổi khám.")
      end

      it "BR-054: tells the patient at once to call 115 when the form mentions a red flag", :aggregate_failures do
        send_form(main_symptom: "Đau ngực và khó thở khi leo cầu thang")
        follow_redirect!

        alert = html.at_css("#red-flag-alert")
        expect(alert["role"]).to eq("alert")
        expect(alert.text).to include("If this is an emergency, call 115 now.", "chest pain", "trouble breathing")
      end

      it "BR-054: shows the 115 alert when only the story, typed without accents, has a red flag", :aggregate_failures do
        send_form(main_symptom: "Ho khan", other_notes: "toi di bo mot doan thi thay kho tho, phai ngoi nghi")
        follow_redirect!

        alert = html.at_css("#red-flag-alert")
        expect(alert.text).to include("If this is an emergency, call 115 now.", "trouble breathing")
      end

      it "shows the form again with the errors for wrong answers", :aggregate_failures do
        expect { send_form(main_symptom: "", severity: "11") }.not_to change(IntakeForm, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at_css("#intake_form_main_symptom_error").text).to eq("Please describe your main symptom.")
        expect(html.at_css("#intake_form_severity_error").text).to eq("Please choose how bad it is, from 1 to 10.")
        # The group of radio buttons says it is invalid, with the value "true" (not an empty attribute).
        expect(html.at_css("fieldset")["aria-invalid"]).to eq("true")
        expect(html.at_css("fieldset")["aria-describedby"]).to eq("intake_form_severity_error")
      end

      it "BR-043: refuses a second form and shows the first one", :aggregate_failures do
        send_form
        expect { send_form(main_symptom: "Something else") }.not_to change(IntakeForm, :count)

        expect(response).to redirect_to(appointment_intake_form_path(appointment))
        follow_redirect!
        expect(html.at_css("#flash-alert").text).to eq("This form was already sent. A sent form cannot be changed.")
        expect(html.text).to include("Dry cough at night")
      end

      it "BR-045: refuses a form for a cancelled appointment" do
        appointment.cancel!
        send_form
        follow_redirect!

        expect(html.at_css("#flash-alert").text).to eq("This appointment is cancelled, so its form can no longer be sent.")
      end
    end

    it "BR-003: gives 404 to another patient and saves nothing", :aggregate_failures do
      sign_in_as(create(:user, password: "fixture-pass-123"))

      expect { send_form }.not_to change(IntakeForm, :count)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET show" do
    before { sign_in_as(patient) }

    it "shows the answers, read only, with the time it was sent", :aggregate_failures do
      create(:intake_form, appointment: appointment, main_symptom: "Dry cough at night", allergies: "Penicillin")
      get appointment_intake_form_path(appointment)

      answers = html.at_css("dl#intake-answers").text.squish
      expect(answers).to include("Dry cough at night", "4–7 days ago", "4 / 10", "Penicillin")
      expect(html.css("dl#intake-answers dt").map { it.text.strip }).to include("In your own words") # the doctor's label differs
      expect(html.css("form input:not([type=hidden]), form textarea")).to be_empty
      expect(html.at_css("main").text).to include("A sent form cannot be changed.")
    end

    it "gives 404 when the form was not sent yet" do
      get appointment_intake_form_path(appointment)

      expect(response).to have_http_status(:not_found)
    end
  end
end
