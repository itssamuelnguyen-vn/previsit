require "rails_helper"

# The intake form (data-model.md, BR-040 to BR-045, BR-054, BR-073). Database examples skip Ruby validations on purpose
# (update_column, save!(validate: false)), so they prove PostgreSQL itself rejects the row.
RSpec.describe IntakeForm, type: :model do
  describe "BR-041: validations" do
    it "is valid with the factory's answers" do
      expect(build(:intake_form)).to be_valid
    end

    it "needs a main symptom, not only spaces, of at most 500 characters", :aggregate_failures do
      expect(build(:intake_form, main_symptom: "   ")).not_to be_valid
      expect(build(:intake_form, main_symptom: "a" * 501)).not_to be_valid
      expect(build(:intake_form, main_symptom: "a" * 500)).to be_valid
    end

    it "states the limit plainly when a text is too long", :aggregate_failures do
      form = build(:intake_form, main_symptom: "a" * 501, other_notes: "a" * 1001)
      form.validate

      expect(form.errors.messages_for(:main_symptom)).to eq([ "Up to 500 characters." ])
      I18n.with_locale(:vi) do
        form.validate
        expect(form.errors.messages_for(:other_notes)).to eq([ "Tối đa 1000 ký tự." ])
      end
    end

    it "accepts only the fixed list for \"when it started\"" do
      expect(build(:intake_form, symptom_start: "last_year")).not_to be_valid
    end

    it "needs a severity from 1 to 10 and stores it as a number", :aggregate_failures do
      expect(build(:intake_form, severity: "0")).not_to be_valid
      expect(build(:intake_form, severity: "11")).not_to be_valid
      expect(build(:intake_form, severity: "abc")).not_to be_valid
      expect(build(:intake_form, severity: "7").severity).to eq(7)
    end

    it "limits the optional texts", :aggregate_failures do
      expect(build(:intake_form, other_notes: "a" * 1001)).not_to be_valid
      expect(build(:intake_form, current_medicines: "a" * 501)).not_to be_valid
      expect(build(:intake_form, allergies: "a" * 501)).not_to be_valid
    end

    it "BR-073: needs the locale to be en or vi" do
      expect(build(:intake_form, locale: "fr")).not_to be_valid
    end
  end

  describe "database constraints" do
    let(:form) { create(:intake_form) }

    it "BR-040: rejects a second form for the same appointment (index_intake_forms_on_appointment_id)" do
      expect { build(:intake_form, appointment: form.appointment).save!(validate: false) }
        .to raise_error(ActiveRecord::RecordNotUnique, /index_intake_forms_on_appointment_id/)
    end

    it "BR-041: rejects answers without a required field (intake_forms_answers_required_check)" do
      expect { form.update_column(:answers, form.answers.except("severity")) }
        .to raise_error(ActiveRecord::CheckViolation, /intake_forms_answers_required_check/)
    end

    it "BR-041: rejects a \"when it started\" outside the list (intake_forms_symptom_start_check)" do
      expect { form.update_column(:answers, form.answers.merge("symptom_start" => "last_year")) }
        .to raise_error(ActiveRecord::CheckViolation, /intake_forms_symptom_start_check/)
    end

    it "BR-073: rejects a locale other than en or vi (intake_forms_locale_check)" do
      expect { form.update_column(:locale, "fr") }.to raise_error(ActiveRecord::CheckViolation, /intake_forms_locale_check/)
    end

    it "BR-054: rejects an unknown red flag code (intake_forms_red_flags_check)" do
      expect { form.update_column(:red_flags, [ "headache" ]) }
        .to raise_error(ActiveRecord::CheckViolation, /intake_forms_red_flags_check/)
    end
  end

  # A keyword rule in code, not AI. Whole words only, never part of a word. A word typed with accents is compared with
  # the accented keyword; a word typed with no accent at all with the keyword's plain form (patients often type
  # Vietnamese without accents). So "ngạt" (blocked nose) is not "ngất" (fainting), but "ngat" could be either.
  describe "BR-054: red flags" do
    def flags_for(text, locale: "vi") = create(:intake_form, main_symptom: text, locale: locale).red_flags

    it "does not mistake a word with other accents for a red flag", :aggregate_failures do
      expect(flags_for("Ngạt mũi, sổ mũi")).to eq([])
      expect(flags_for("đau một xíu")).to eq([])
    end

    it "finds Vietnamese red flags typed with accents", :aggregate_failures do
      expect(flags_for("Đau ngực")).to eq([ "chest_pain" ])
      expect(flags_for("bị ngất hôm qua")).to eq([ "fainting" ])
    end

    it "finds Vietnamese red flags typed without accents, đ written as d", :aggregate_failures do
      expect(flags_for("dau nguc")).to eq([ "chest_pain" ])
      expect(flags_for("kho tho")).to eq([ "trouble_breathing" ])
    end

    it "accepts accents typed as separate marks (Unicode NFD)" do
      expect(flags_for("Đau ngực".unicode_normalize(:nfd))).to eq([ "chest_pain" ])
    end

    it "needs the words of a phrase next to each other" do
      expect(flags_for("đau lưng, ngực hơi tức")).to eq([])
    end

    it "flags \"Không đau ngực\" too: negation is not understood, and a false alarm is safer than a missed one" do
      expect(flags_for("Không đau ngực")).to eq([ "chest_pain" ])
    end

    it "looks in the other notes too" do
      expect(create(:intake_form, other_notes: "Chảy máu nhiều sau khi nhổ răng").red_flags).to eq([ "heavy_bleeding" ])
    end

    # PR D: "In your own words" invites long stories, typed the way many patients type: no accents, rambling.
    it "finds red flags in a long story typed without accents, anywhere in it", :aggregate_failures do
      story = "hom truoc di lam ve leo 3 tang cau thang thi thay tuc nguc voi hoi kho tho, ngoi nghi tam 5 phut thi " \
              "do. dem nam ho khan nhieu lam, ngu khong ngon. me toi bi benh tim nen toi hoi lo, hom nay da do hon " \
              "nhung van con met, an uong binh thuong, khong sot. con co mot lan suyt nua thi xiu o cho lam"
      form = create(:intake_form, main_symptom: "Ho khan", other_notes: story)

      expect(form.red_flags).to contain_exactly("chest_pain", "trouble_breathing", "fainting")
    end

    it "finds nothing in a long story with no red flag" do
      story = "hom qua di mua ve bi uot mua, sang nay thuc day thay dau hong, so mui, hat hoi lien tuc. " \
              "toi da uong nuoc am voi mat ong nhung chua do, van di lam binh thuong"
      expect(create(:intake_form, main_symptom: "Đau họng", other_notes: story).red_flags).to eq([])
    end

    describe "in an English form" do
      it "finds whole English words and phrases", :aggregate_failures do
        expect(flags_for("Mild chest pain when climbing stairs", locale: "en")).to eq([ "chest_pain" ])
        expect(flags_for("Shortness of breath at night", locale: "en")).to eq([ "trouble_breathing" ])
        expect(flags_for("I fainted at work", locale: "en")).to eq([ "fainting" ])
        expect(flags_for("I can’t breathe when I lie down", locale: "en")).to eq([ "trouble_breathing" ])
      end

      it "does not match part of a longer word", :aggregate_failures do
        expect(flags_for("The rash is faintly red", locale: "en")).to eq([])
        expect(flags_for("Chest x-ray was fine, no pain", locale: "en")).to eq([])
        expect(flags_for("Dry cough and a runny nose", locale: "en")).to eq([])
      end
    end
  end

  # Owner's choice, 2026-12-11: the summary's first line is made by code, never by the AI.
  describe "BR-053: #digest" do
    let(:answers) do
      { main_symptom: "Sore throat  and a\ndry cough", symptom_start: "1_3_days", severity: 3,
        current_medicines: "Honey and warm water", allergies: "Penicillin" }
    end

    it "joins the structured answers with \" · \", in English" do
      expect(build(:intake_form, locale: "en", **answers).digest)
        .to eq("Sore throat and a dry cough · started: 1–3 days ago · severity: 3/10 · medicines: Honey and warm water · " \
               "allergies: Penicillin")
    end

    it "joins them in Vietnamese" do
      form = build(:intake_form, locale: "vi", **answers, main_symptom: "Đau họng và ho khan", symptom_start: "today")

      expect(form.digest).to eq("Đau họng và ho khan · bắt đầu: hôm nay · mức độ: 3/10 · thuốc đang dùng: Honey and warm water · " \
                                "dị ứng: Penicillin")
    end

    it "says \"not given\" for an empty answer, never leaves it out (EN and VI)", :aggregate_failures do
      expect(build(:intake_form, locale: "en", **answers, current_medicines: "", allergies: " ").digest)
        .to eq("Sore throat and a dry cough · started: 1–3 days ago · severity: 3/10 · medicines: not given · allergies: not given")
      expect(build(:intake_form, locale: "vi", **answers, current_medicines: nil, allergies: nil).digest)
        .to end_with("thuốc đang dùng: chưa ghi · dị ứng: chưa ghi")
    end

    it "uses the form's language, not the reader's (BR-073)" do
      digest = I18n.with_locale(:en) { build(:intake_form, locale: "vi", **answers).digest }

      expect(digest).to include("bắt đầu: 1–3 ngày trước")
    end
  end

  describe "BR-042: late" do
    let(:appointment) { create(:appointment, availability_slot: create(:availability_slot, starts_at: 1.day.from_now.change(min: 0))) }
    let(:starts_at) { appointment.availability_slot.starts_at }

    it "is late when sent less than 1 hour before the visit" do
      travel_to(starts_at - 59.minutes) { expect(create(:intake_form, appointment: appointment)).to be_late }
    end

    it "is on time when sent 1 hour or more before the visit" do
      travel_to(starts_at - 1.hour) { expect(create(:intake_form, appointment: appointment)).not_to be_late }
    end
  end

  # data-model.md "Send the form".
  describe ".submit" do
    let(:appointment) { create(:appointment, availability_slot: create(:availability_slot, starts_at: 1.day.from_now.change(min: 0))) }
    let(:starts_at) { appointment.availability_slot.starts_at }
    let(:answers) { { main_symptom: "Dry cough at night", symptom_start: "4_7_days", severity: "4" } }

    def submit(locale: "vi") = described_class.submit(appointment: appointment, answers: answers, locale: locale)
    def refusal(form) = form.errors.first&.message

    it "saves the form with the request's locale (BR-073)", :aggregate_failures do
      form = submit

      expect(form).to be_persisted
      expect(form.reload).to have_attributes(locale: "vi", severity: 4, appointment: appointment)
    end

    it "locks the appointment row first, the lock cancel! takes too (BR-045)" do
      expect(appointment).to receive(:lock!).and_call_original

      submit
    end

    it "BR-043: accepts a form exactly 10 minutes before the visit" do
      travel_to(starts_at - 10.minutes) { expect(submit).to be_persisted }
    end

    it "BR-043: refuses a form less than 10 minutes before the visit", :aggregate_failures do
      travel_to(starts_at - 9.minutes) do
        form = submit
        expect(form).not_to be_persisted
        expect(refusal(form)).to eq("It is too late to send the form: the visit starts in less than 10 minutes.")
      end
    end

    it "BR-045: refuses a form for a cancelled appointment" do
      appointment.cancel!

      expect(refusal(submit)).to eq("This appointment is cancelled, so its form can no longer be sent.")
    end

    it "BR-043: refuses a second form for the same appointment", :aggregate_failures do
      submit

      expect { submit }.not_to change(described_class, :count)
      expect(refusal(submit)).to eq("This form was already sent. A sent form cannot be changed.")
    end

    # Two tabs at the same moment both pass the check; the unique index stops the second insert.
    it "gives the same message when the unique index wins the race, not a 500", :aggregate_failures do
      create(:intake_form, appointment: appointment)
      allow(appointment).to receive(:intake_form).and_return(nil)

      form = submit

      expect(form).not_to be_persisted
      expect(refusal(form)).to eq("This form was already sent. A sent form cannot be changed.")
    end

    describe "BR-050: the AI summary" do
      include ActiveJob::TestHelper

      it "creates a pending summary in the same transaction, and enqueues the job with its id", :aggregate_failures do
        form = nil

        expect { form = submit }.to change(VisitSummary, :count).by(1)
        expect(form.visit_summary).to be_pending
        expect(SummarizeIntakeFormJob).to have_been_enqueued.with(form.visit_summary.id)
      end

      it "creates no summary and enqueues nothing when the form is refused", :aggregate_failures do
        appointment.cancel!

        expect { submit }.not_to change(VisitSummary, :count)
        expect(SummarizeIntakeFormJob).not_to have_been_enqueued
      end

      # ADR-0002, point 4: a job enqueued inside the transaction waits for the commit, and is dropped on a rollback.
      # Otherwise it could start before its row is visible, or run for a row that never existed.
      it "enqueues the job only after the commit, never after a rollback", :aggregate_failures do
        ActiveRecord::Base.transaction do
          submit
          expect(SummarizeIntakeFormJob).not_to have_been_enqueued # not yet: still inside the transaction
          raise ActiveRecord::Rollback
        end

        expect(SummarizeIntakeFormJob).not_to have_been_enqueued
        expect(VisitSummary.count).to eq(0)
      end
    end

    it "keeps field errors for wrong answers", :aggregate_failures do
      answers[:main_symptom] = ""
      form = submit

      expect(form).not_to be_persisted
      expect(form.errors[:main_symptom]).to be_present
    end
  end
end
