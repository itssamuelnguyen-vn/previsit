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

  describe "BR-065: the demo patients have a display name, so a visitor sees the feature at once" do
    it "gives each patient in DemoAccounts its name, with Vietnamese accents", :aggregate_failures do
      load_seeds

      expect(User.patient.pluck(:email_address, :display_name))
        .to contain_exactly([ "patient1@example.com", "Ngọc Anh (demo)" ], [ "patient2@example.com", "Minh Khôi (demo)" ])
      expect(User.patient).to all(be_demo_account)
    end
  end

  # v0.2: the doctor's appointment page can be shown without an API key (owner's plan for PR 3).
  describe "demo appointments for the doctor's appointment page" do
    include ActiveJob::TestHelper

    let(:lan) { User.find_by!(email_address: "doctor1@example.com") }
    let(:appointments) { Appointment.joins(:availability_slot).where(availability_slots: { doctor_id: lan.id }) }

    def summaries = VisitSummary.where(intake_form: IntakeForm.where(appointment: appointments))

    it "creates 5 appointments with Lan Pham: three summaries ready (VI with a red flag, two EN), one failed, one with no form",
       :aggregate_failures do
      load_seeds

      expect(appointments.count).to eq(5)
      expect(appointments.left_joins(:intake_form).where(intake_forms: { id: nil }).count).to eq(1)

      ready = summaries.ready.includes(:intake_form)
      expect(ready.map { it.intake_form.locale }).to contain_exactly("vi", "en", "en")
      expect(summaries.failed.pluck(:error_code)).to contain_exactly("rate_limited")
      expect(summaries.failed).to all(be_retriable) # Try again is offered on the demo
    end

    # BR-053, v0.2 format: the digest line is made by code; the AI text is only "•" points from the patient's story.
    it "writes the ready summaries in the v0.2 format: \"•\" points from the story, or no AI text without a story",
       :aggregate_failures do
      load_seeds

      with_story, without_story = summaries.ready.includes(:intake_form).partition { it.intake_form.story.present? }
      # One in each language with AI points (the README's doctor screenshot uses the English one).
      expect(with_story.map { it.intake_form.locale }).to contain_exactly("vi", "en")
      expect(with_story.flat_map { it.content.lines.map(&:strip) }).to all(start_with("• "))
      expect(with_story.map { it.content.lines.count }).to all(be_between(1, 4))
      # BR-053: no story, no LLM call, so a ready summary with no AI text. One stays in the demo to show it.
      expect(without_story.map { [ it.intake_form.locale, it.content ] }).to eq([ [ "en", "" ] ])
    end

    it "gives the VI story the red flags a patient typed without accents (BR-054)" do
      load_seeds

      vi = summaries.ready.includes(:intake_form).find { it.intake_form.locale == "vi" }.intake_form
      expect(vi.red_flags).to contain_exactly("chest_pain", "trouble_breathing")
    end

    it "is safe to run twice: nothing is duplicated" do
      load_seeds

      expect { load_seeds }.not_to change { [ Appointment.count, IntakeForm.count, VisitSummary.count, AvailabilitySlot.count ] }
    end

    it "enqueues no summary job, so it never calls the LLM" do
      expect { load_seeds }.not_to have_enqueued_job(SummarizeIntakeFormJob)
    end

    # Production runs the seeds at every boot (bin/docker-entrypoint), then requeue_stale! (config/puma.rb).
    it "BR-052: leaves no pending summary, so the boot requeue never sends a seeded one to the LLM", :aggregate_failures do
      load_seeds
      travel 1.hour

      expect(summaries.pending).to be_empty
      expect { VisitSummary.requeue_stale! }.not_to have_enqueued_job(SummarizeIntakeFormJob)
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
