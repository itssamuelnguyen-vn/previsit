require "rails_helper"

# The doctor's appointment page: GET /schedule/appointments/:id and POST .../summary_retry (BR-004, BR-005, BR-052,
# BR-054, BR-056, BR-073). The rules of retrying live in VisitSummary#retry! (spec/models/visit_summary_spec.rb).
RSpec.describe "Doctor appointments", type: :request do
  include ActiveJob::TestHelper

  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
  end

  def html = Nokogiri::HTML(response.body)
  def at(day, hour, min = 0) = Time.zone.local(2026, 12, day, hour, min)

  # Tuesday 8 Dec 2026, 10:00 in Vietnam.
  before { travel_to at(8, 10) }

  let(:lan) { create(:doctor_profile, display_name: "Lan Pham (demo)", specialty: "general_practice").user.tap { it.update!(password: "fixture-pass-123") } }
  let(:minh) { create(:doctor_profile, display_name: "Minh Tran (demo)").user.tap { it.update!(password: "fixture-pass-123") } }
  let(:patient) { create(:user, email_address: "an.nguyen@example.com", password: "fixture-pass-123") }
  let(:appointment) { create(:appointment, patient: patient, availability_slot: create(:availability_slot, doctor: lan, starts_at: at(9, 9, 30))) }

  def form_for(appointment, **answers)
    create(:intake_form, appointment: appointment, locale: "vi", main_symptom: "Ho khan về đêm", **answers)
  end

  def summary_for(appointment, *traits, **attributes)
    create(:visit_summary, *traits, intake_form: form_for(appointment), **attributes)
  end

  describe "GET /schedule/appointments/:id" do
    it "sends a signed-out visitor to sign in" do
      get schedule_appointment_path(appointment)

      expect(response).to redirect_to(new_session_path)
    end

    it "BR-004: gives 404 to another doctor" do
      sign_in_as(minh)
      get schedule_appointment_path(appointment)

      expect(response).to have_http_status(:not_found)
    end

    it "BR-005: gives 404 to the patient, even the appointment's own" do
      sign_in_as(patient)
      get schedule_appointment_path(appointment)

      expect(response).to have_http_status(:not_found)
    end

    context "when the appointment's doctor opens it" do
      before { sign_in_as(lan) }

      # PR B (owner's plan): the visit's date and time is the heading; the patient is the line under it.
      it "titles the page with the visit's date and time, the patient on the line below", :aggregate_failures do
        get schedule_appointment_path(appointment)

        expect(response).to have_http_status(:ok)
        expect(html.at_css("h1").text.squish).to eq("Wednesday 9 December · 09:30")
        expect(html.at_css(".page-sub").text).to include("an.nguyen@example.com")
      end

      it "starts with a link back to the schedule week of the visit" do
        get schedule_appointment_path(appointment)

        first_link = html.at_css("main a")
        expect([ first_link.text.squish, first_link["href"] ])
          .to eq([ "‹ Back to the schedule", availability_slots_path(week: "2026-12-07", locale: :en) ])
      end

      it "shows the AI summary before the patient's answers" do
        summary_for(appointment, :ready)
        get schedule_appointment_path(appointment)

        ids = html.css("section#ai-summary, section#intake-form").map { it["id"] }
        expect(ids).to eq(%w[ai-summary intake-form])
      end

      it "BR-054: puts the red flags first, as an alert, in the doctor's language", :aggregate_failures do
        form_for(appointment, main_symptom: "Đau ngực khi leo cầu thang")
        get schedule_appointment_path(appointment, locale: :vi)

        alert = html.at_css("main #red-flag-alert")
        expect(alert["role"]).to eq("alert")
        expect(alert.text).to include("Có thể có triệu chứng khẩn cấp", "đau ngực")
        expect(html.css("main > *").index { it["id"] == "red-flag-alert" || it.at_css("#red-flag-alert") }).to be < 3
      end

      describe "the form" do
        it "shows the sent answers, and the late mark when it was sent less than 1 hour before (BR-042)", :aggregate_failures do
          travel_to(at(9, 9)) { form_for(appointment, allergies: "Penicillin") }
          get schedule_appointment_path(appointment)

          expect(html.at_css("dl#intake-answers").text).to include("Ho khan về đêm", "Penicillin")
          expect(html.at_css(".badge-warn").text).to eq("Late")
        end

        # Advisor's check of PR D: the patient's form says "In your own words"; the doctor reads the patient's words.
        it "names the story \"Patient's own words\" for the doctor, in English and Vietnamese", :aggregate_failures do
          form_for(appointment, other_notes: "dem nam ho nhieu")
          labels = -> { html.css("dl#intake-answers dt").map { it.text.strip } }

          get schedule_appointment_path(appointment)
          expect(labels.call).to include("Patient's own words")
          expect(labels.call).not_to include("In your own words")

          get schedule_appointment_path(appointment, locale: :vi)
          expect(labels.call).to include("Lời kể của bệnh nhân")
          expect(labels.call).not_to include("Kể thêm bằng lời của bạn")
        end

        it "says when the patient has not sent it yet" do
          get schedule_appointment_path(appointment)

          expect(html.at_css("#intake-form").text).to include("The patient has not sent the form yet.")
        end

        it "says when the deadline passed without a form (BR-043)" do
          travel_to at(9, 9, 25)
          get schedule_appointment_path(appointment)

          expect(html.at_css("#intake-form").text).to include("The patient did not send the form before the deadline.")
        end
      end

      describe "the AI summary" do
        it "BR-056, BR-073: shows the AI points as plain text, in the form's language, with the label", :aggregate_failures do
          summary_for(appointment, :ready, content: "• Ho khan nhiều về đêm.\n• Ngủ không ngon.")
          get schedule_appointment_path(appointment)

          text = html.at_css("#summary-points #summary-text")
          expect(text.text).to eq("• Ho khan nhiều về đêm.\n• Ngủ không ngon.")
          expect(text["lang"]).to eq("vi")
          expect(html.at_css("#summary-points").text).to include("AI summary, not a diagnosis. Please confirm with the patient.")
        end

        # BR-053 (owner's choice, 2026-12-11): the first line is made by code from the answers, so it carries no AI label.
        describe "BR-053: the digest line" do
          let(:form) do
            form_for(appointment, symptom_start: "1_3_days", severity: 3, current_medicines: "", allergies: "Penicillin",
                                  other_notes: "dem nam ho nhieu")
          end

          it "comes first, word for word, in the form's language, outside the AI-labelled part", :aggregate_failures do
            create(:visit_summary, :ready, intake_form: form, content: "• Ho nhiều về đêm.")
            get schedule_appointment_path(appointment)

            digest = html.at_css("#ai-summary #summary-digest")
            expect(digest.text).to eq("Ho khan về đêm · bắt đầu: 1–3 ngày trước · mức độ: 3/10 · thuốc đang dùng: chưa ghi · dị ứng: Penicillin")
            expect(digest["lang"]).to eq("vi")
            expect(digest.ancestors("#summary-points")).to be_empty
            expect(digest.text).not_to include("AI")
          end

          it "shows only the digest, with no AI label, when the patient wrote no story", :aggregate_failures do
            create(:visit_summary, :ready, intake_form: form, content: "")
            get schedule_appointment_path(appointment)

            expect(html.at_css("#summary-digest")).to be_present
            expect(html.at_css("#summary-points")).to be_nil
            expect(html.at_css("#ai-summary").text).not_to include("AI summary, not a diagnosis")
          end

          it "is there while the AI points are pending or failed", :aggregate_failures do
            summary = create(:visit_summary, intake_form: form)
            get schedule_appointment_path(appointment)
            expect(html.at_css("#summary-digest")).to be_present

            summary.fail!("rate_limited")
            get schedule_appointment_path(appointment)
            expect(html.at_css("#summary-digest")).to be_present
          end
        end

        it "BR-056: has the label in Vietnamese under /vi" do
          summary_for(appointment, :ready)
          get schedule_appointment_path(appointment, locale: :vi)

          expect(html.at_css("#ai-summary").text)
            .to include("Tóm tắt bằng AI, không phải chẩn đoán. Vui lòng xác nhận lại với bệnh nhân.")
        end

        # The summary comes from an LLM and quotes the patient: never html_safe, never Markdown.
        it "escapes the summary: markup in it shows as text, never as HTML", :aggregate_failures do
          summary_for(appointment, :ready, content: "<script>alert(1)</script> **bold** <b>x</b>")
          get schedule_appointment_path(appointment)

          expect(html.at_css("#summary-text").text).to eq("<script>alert(1)</script> **bold** <b>x</b>")
          expect(html.css("#summary-text script, #summary-text b, #summary-text strong")).to be_empty
        end

        it "explains a failed summary by its error code, and offers Retry", :aggregate_failures do
          summary = summary_for(appointment, :failed, error_code: "rate_limited")
          get schedule_appointment_path(appointment)

          expect(html.at_css("#ai-summary").text).to include("The AI service has reached its usage limit for now.")
          expect(html.at_css("#ai-summary form")["action"]).to eq(summary_retry_schedule_appointment_path(summary.intake_form.appointment))
        end

        it "explains every error code in English and Vietnamese", :aggregate_failures do
          VisitSummary::ERROR_CODES.each do |code|
            expect(I18n.t("visit_summaries.errors.#{code}", locale: :en)).to be_present
            expect(I18n.t("visit_summaries.errors.#{code}", locale: :vi)).to be_present
          end
        end

        # 1) Forms sent before the AI summary existed (PR #49) have none; nothing is backfilled.
        it "says \"No summary\" for a sent form without one, not that it is coming", :aggregate_failures do
          form_for(appointment)
          get schedule_appointment_path(appointment)

          expect(html.at_css("#ai-summary").text).to include("No summary")
          expect(html.at_css("#ai-summary").text).not_to include("once the patient sends the form")
          expect(html.at_css("#ai-summary form")).to be_nil
        end

        it "says it in Vietnamese under /vi" do
          form_for(appointment)
          get schedule_appointment_path(appointment, locale: :vi)

          expect(html.at_css("#ai-summary").text).to include("Không có bản tóm tắt")
        end

        it "says a pending summary is being prepared, with a Check again link and no Retry", :aggregate_failures do
          summary_for(appointment)
          get schedule_appointment_path(appointment)

          expect(html.at_css("#ai-summary").text).to include("Preparing the points from the patient's own words")
          expect(html.at_css("#ai-summary a")["href"]).to eq(schedule_appointment_path(appointment))
          expect(html.at_css("#ai-summary form")).to be_nil
        end

        it "offers Retry for a summary pending more than 10 minutes (a lost job)" do
          summary_for(appointment)
          travel 11.minutes
          get schedule_appointment_path(appointment)

          expect(html.at_css("#ai-summary form")).to be_present
        end

        it "shows a cancelled appointment, marked, with no Retry", :aggregate_failures do
          summary_for(appointment, :failed)
          appointment.update_columns(status: "cancelled", cancelled_at: Time.current)
          get schedule_appointment_path(appointment)

          expect(response).to have_http_status(:ok)
          expect(html.at_css("h1 + p, .page-sub").text).to include("Cancelled")
          expect(html.at_css("#ai-summary form")).to be_nil
        end
      end

      it "is in Vietnamese under /vi" do
        get schedule_appointment_path(appointment, locale: :vi)

        expect(html.at_css("#intake-form").text).to include("Bệnh nhân chưa gửi phiếu khám.")
      end
    end
  end

  describe "POST /schedule/appointments/:id/summary_retry" do
    def retry_summary(target = appointment) = post summary_retry_schedule_appointment_path(target)

    it "sends a signed-out visitor to sign in" do
      retry_summary

      expect(response).to redirect_to(new_session_path)
    end

    it "BR-004: gives 404 to another doctor and enqueues nothing", :aggregate_failures do
      summary_for(appointment, :failed)
      sign_in_as(minh)

      retry_summary

      expect(response).to have_http_status(:not_found)
      expect(SummarizeIntakeFormJob).not_to have_been_enqueued
    end

    it "BR-005: gives 404 to the patient and enqueues nothing", :aggregate_failures do
      summary_for(appointment, :failed)
      sign_in_as(patient)

      retry_summary

      expect(response).to have_http_status(:not_found)
      expect(SummarizeIntakeFormJob).not_to have_been_enqueued
    end

    context "when the appointment's doctor presses Retry" do
      before { sign_in_as(lan) }

      it "BR-052: sets a failed summary back to pending and enqueues the job once", :aggregate_failures do
        summary = summary_for(appointment, :failed)

        retry_summary

        expect(summary.reload).to be_pending
        expect(SummarizeIntakeFormJob).to have_been_enqueued.with(summary.id).once
        expect(response).to redirect_to(schedule_appointment_path(appointment))
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to eq("The summary is being written again.")
      end

      it "enqueues once when pressed twice, and says so calmly the second time", :aggregate_failures do
        summary_for(appointment, :failed)

        2.times { retry_summary }

        expect(SummarizeIntakeFormJob).to have_been_enqueued.once
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to eq("The summary is already being prepared.")
      end

      it "enqueues a summary pending more than 10 minutes, not a fresh one", :aggregate_failures do
        summary_for(appointment)
        retry_summary
        expect(SummarizeIntakeFormJob).not_to have_been_enqueued

        travel 11.minutes
        retry_summary
        expect(SummarizeIntakeFormJob).to have_been_enqueued.once
      end

      # BR-052 (v0.13): all 4 calls used is not a dead end. Retry starts a new count, so the job really calls the LLM
      # again instead of failing at once with "unavailable" (SummarizeIntakeFormJob#out_of_calls).
      context "when all 4 LLM calls of the summary are used" do
        let(:writer) { instance_double(VisitSummaryWriter, call: VisitSummaryWriter::Result.new(text: "• The patient coughs at night.", output_tokens: 9)) }

        before { allow(VisitSummaryWriter).to receive(:new).and_return(writer) }

        def form_with_story = form_for(appointment, other_notes: "Ho nhiều về đêm")

        it "BR-052: Retry on a failed summary starts a new count, and the job calls the LLM again", :aggregate_failures do
          summary = create(:visit_summary, :failed, error_code: "rate_limited", llm_calls: 4, intake_form: form_with_story)

          perform_enqueued_jobs { retry_summary }

          expect(writer).to have_received(:call).once
          expect(summary.reload).to have_attributes(status: "ready", llm_calls: 1, error_code: nil)
        end

        it "BR-052: offers Retry on a summary stuck pending with no call left (its job was lost), and Retry works", :aggregate_failures do
          summary = create(:visit_summary, llm_calls: 4, intake_form: form_with_story)
          travel 11.minutes
          get schedule_appointment_path(appointment)
          expect(html.at_css("#ai-summary form")).to be_present

          perform_enqueued_jobs { retry_summary }

          expect(writer).to have_received(:call).once
          expect(summary.reload).to have_attributes(status: "ready", llm_calls: 1)
        end
      end

      # 2) Two tabs: Try again pressed in an old tab after the summary became ready. The notice says what is true now.
      it "leaves a ready summary alone and says it is already there (EN, VI)", :aggregate_failures do
        summary_for(appointment, :ready)

        retry_summary
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to eq("The summary is already there.")

        post summary_retry_schedule_appointment_path(appointment, locale: :vi)
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to eq("Bản tóm tắt đã có.")
        expect(SummarizeIntakeFormJob).not_to have_been_enqueued
      end

      it "says a pending summary is still being prepared" do
        summary_for(appointment)
        retry_summary
        follow_redirect!

        expect(html.at_css("#flash-notice").text).to eq("The summary is already being prepared.")
      end

      # 3) Back to the appointment page with one calm notice, not "not allowed" on the home page.
      it "a) refuses a cancelled appointment, even posted directly, back on its page with one calm notice", :aggregate_failures do
        summary = summary_for(appointment, :failed)
        appointment.update_columns(status: "cancelled", cancelled_at: Time.current)

        retry_summary

        expect(summary.reload).to be_failed
        expect(SummarizeIntakeFormJob).not_to have_been_enqueued
        expect(response).to redirect_to(schedule_appointment_path(appointment))
        follow_redirect!
        expect(html.css(".flash").map { it.text.squish }).to eq([ "This appointment is cancelled, so its summary is not written again." ])
      end

      it "says it in Vietnamese under /vi" do
        summary_for(appointment, :failed)
        appointment.update_columns(status: "cancelled", cancelled_at: Time.current)
        post summary_retry_schedule_appointment_path(appointment, locale: :vi)
        follow_redirect!

        expect(html.at_css("#flash-notice").text).to eq("Lịch hẹn đã huỷ, không tạo lại bản tóm tắt.")
      end

      it "b) gives 404, not a 500, when there is no form or no summary yet", :aggregate_failures do
        retry_summary
        expect(response).to have_http_status(:not_found)

        form_for(appointment)
        retry_summary
        expect(response).to have_http_status(:not_found)
      end

      it "allows 5 retries in 10 minutes per doctor, then refuses calmly", :aggregate_failures do
        summary = summary_for(appointment, :failed)
        5.times { retry_summary; summary.update_columns(status: "failed", error_code: "rate_limited") }
        expect(SummarizeIntakeFormJob).to have_been_enqueued.exactly(5).times

        retry_summary

        expect(SummarizeIntakeFormJob).to have_been_enqueued.exactly(5).times
        follow_redirect!
        expect(html.at_css("#flash-alert").text).to eq("You have retried many times. Please wait a few minutes.")
      end

      it "counts the limit per doctor: another doctor is not limited" do
        5.times { retry_summary }
        other = create(:appointment, availability_slot: create(:availability_slot, doctor: minh, starts_at: at(10, 9)))
        create(:visit_summary, :failed, intake_form: form_for(other))
        sign_in_as(minh)

        expect { retry_summary(other) }.to have_enqueued_job(SummarizeIntakeFormJob)
      end
    end
  end
end
