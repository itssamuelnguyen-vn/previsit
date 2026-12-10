require "rails_helper"

RSpec.describe "db/seeds.rb" do
  def load_seeds
    expect { load Rails.root.join("db/seeds.rb") }.to output(/Seeds:/).to_stdout
  end

  describe "BR-002 / BR-008: demo accounts can sign in at once" do
    it "creates 3 doctors with profiles and 2 patients, all confirmed", :aggregate_failures do
      load_seeds

      expect(User.doctor.count).to eq(3)
      expect(User.patient.count).to eq(2)
      expect(DoctorProfile.count).to eq(3)
      expect(User.where(confirmed_at: nil)).to be_empty
    end
  end

  # v0.2: the doctor's appointment page can be shown without an API key (owner's plan for PR 3).
  describe "demo appointments for the doctor's appointment page" do
    include ActiveJob::TestHelper

    let(:lan) { User.find_by!(email_address: "doctor1@example.com") }
    let(:appointments) { Appointment.joins(:availability_slot).where(availability_slots: { doctor_id: lan.id }) }

    def summaries = VisitSummary.where(intake_form: IntakeForm.where(appointment: appointments))

    it "creates 5 appointments with Lan Pham: summaries ready (VI with a red flag, EN), pending, failed, and one with no form",
       :aggregate_failures do
      load_seeds

      expect(appointments.count).to eq(5)
      expect(appointments.left_joins(:intake_form).where(intake_forms: { id: nil }).count).to eq(1)

      ready = summaries.ready.includes(:intake_form)
      expect(ready.map { it.intake_form.locale }).to contain_exactly("vi", "en")
      expect(ready.find { it.intake_form.locale == "vi" }.intake_form.red_flags).to eq([ "chest_pain" ])
      expect(summaries.failed.pluck(:error_code)).to eq([ "rate_limited" ])
      expect(summaries.pending.sole).to be_retriable # waited more than 10 minutes: Try again is offered
    end

    it "writes the ready summaries in the format of a real Gemini answer: one plain paragraph", :aggregate_failures do
      load_seeds

      summaries.ready.pluck(:content).each do |content|
        expect(content.lines.count).to eq(1)
        expect(content).not_to match(/[#*\-]\s|\n/) # no Markdown, no list
      end
    end

    it "is safe to run twice: nothing is duplicated" do
      load_seeds

      expect { load_seeds }.not_to change { [ Appointment.count, IntakeForm.count, VisitSummary.count, AvailabilitySlot.count ] }
    end

    it "enqueues no summary job, so it never calls the LLM" do
      expect { load_seeds }.not_to have_enqueued_job(SummarizeIntakeFormJob)
    end
  end

  # PR A (owner's plan, 2026-12-10): after db:seed:replant the demo must have free times and a patient who can book.
  describe "free times and demo patients" do
    def upcoming(email) = User.find_by!(email_address: email).appointments.upcoming.count

    it "gives every doctor free times from tomorrow to the 14th day, Monday to Friday, 4 a day", :aggregate_failures do
      load_seeds
      days = (1..14).map { Time.zone.today + it }.reject { it.saturday? || it.sunday? }

      User.doctor.each do |doctor|
        free = AvailabilitySlot.bookable.where(doctor: doctor)
        expect(free.map { it.starts_at.to_date }.uniq.sort).to eq(days)
        expect(free.map { it.starts_at.strftime("%H:%M") }.uniq.sort).to eq(%w[09:00 09:30 14:00 14:30])
      end
    end

    it "leaves patient1, the demo login, with fewer than 3 upcoming appointments, so they can still book (BR-022)",
       :aggregate_failures do
      load_seeds

      expect(upcoming("patient1@example.com")).to eq(2)
      patient1 = User.find_by!(email_address: "patient1@example.com")
      expect(Appointment.book(slot: AvailabilitySlot.bookable.first, patient: patient1)).to be_persisted
    end

    it "gives patient2, background data, the business maximum of 3 upcoming appointments" do
      load_seeds

      expect(upcoming("patient2@example.com")).to eq(3)
    end
  end
end
