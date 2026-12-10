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

  # A keyword rule in code, not AI. Patients often type Vietnamese without its accents, so both must match.
  describe "BR-054: red flags" do
    def flags_for(**answers) = create(:intake_form, **answers).red_flags

    it "finds them in English", :aggregate_failures do
      expect(flags_for(main_symptom: "Mild chest pain when climbing stairs")).to eq([ "chest_pain" ])
      expect(flags_for(main_symptom: "Shortness of breath at night")).to eq([ "trouble_breathing" ])
    end

    it "finds them in Vietnamese, with or without accents", :aggregate_failures do
      expect(flags_for(main_symptom: "Tôi bị khó thở và đau ngực")).to contain_exactly("chest_pain", "trouble_breathing")
      expect(flags_for(main_symptom: "hom qua bi ngat xiu")).to eq([ "fainting" ])
    end

    it "looks in the other notes too" do
      expect(flags_for(other_notes: "Chảy máu nhiều sau khi nhổ răng")).to eq([ "heavy_bleeding" ])
    end

    it "finds nothing in an ordinary form" do
      expect(flags_for(main_symptom: "Dry cough and a runny nose")).to eq([])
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

    it "keeps field errors for wrong answers", :aggregate_failures do
      answers[:main_symptom] = ""
      form = submit

      expect(form).not_to be_persisted
      expect(form.errors[:main_symptom]).to be_present
    end
  end
end
