require "rails_helper"

# Database rules of appointments (data-model.md, ADR-0001). Each database example skips Ruby validations on purpose
# (update_column, save!(validate: false)), so it proves PostgreSQL itself rejects the row.
RSpec.describe Appointment, type: :model do
  let(:slot) { create(:availability_slot) }

  describe "BR-020: at most one booked appointment per slot (index_appointments_on_slot_when_booked)" do
    before { create(:appointment, availability_slot: slot) }

    # A saved patient: saving a new one would also validate this appointment through user.appointments, and the
    # uniqueness validation would stop the patient from saving before the database is ever asked.
    it "rejects a second booked appointment in the database" do
      expect { build(:appointment, availability_slot: slot, patient: create(:user)).save!(validate: false) }
        .to raise_error(ActiveRecord::RecordNotUnique, /index_appointments_on_slot_when_booked/)
    end

    # ADR-0001 keeps this validation only for a clear message in the normal case; the index above handles the race.
    it "gives a clear form error for a second booked appointment", :aggregate_failures do
      second = build(:appointment, availability_slot: slot)

      expect(second).not_to be_valid
      expect(second.errors.messages_for(:availability_slot_id))
        .to eq([ "This time slot was just booked by someone else. Please choose another time." ])
    end
  end

  describe "BR-031: a cancelled appointment frees its slot" do
    before { create(:appointment, :cancelled, availability_slot: slot) }

    it "lets another patient book the same slot" do
      expect { create(:appointment, availability_slot: slot) }.not_to raise_error
    end
  end

  describe "BR-024: status is booked or cancelled (appointments_status_check)" do
    let(:appointment) { create(:appointment, availability_slot: slot) }

    it "rejects any other status in the database" do
      expect { appointment.update_column(:status, "pending") }
        .to raise_error(ActiveRecord::CheckViolation, /appointments_status_check/)
    end
  end

  describe "cancelled_at is set exactly when cancelled (appointments_cancelled_at_check)" do
    it "rejects a booked appointment with cancelled_at" do
      expect { build(:appointment, availability_slot: slot, cancelled_at: Time.current).save!(validate: false) }
        .to raise_error(ActiveRecord::CheckViolation, /appointments_cancelled_at_check/)
    end

    it "rejects a cancelled appointment without cancelled_at" do
      expect { build(:appointment, availability_slot: slot, status: "cancelled").save!(validate: false) }
        .to raise_error(ActiveRecord::CheckViolation, /appointments_cancelled_at_check/)
    end
  end

  # data-model.md "Book a slot". The race with a slot delete is in booking_race_spec.rb (real threads).
  describe ".book" do
    # Tuesday 8 Dec 2026, 10:00 in Vietnam.
    before { travel_to Time.zone.local(2026, 12, 8, 10, 0) }

    let(:patient) { create(:user) }
    let(:slot) { create(:availability_slot, starts_at: at(14)) }

    def at(hour, min = 0, day: 8) = Time.zone.local(2026, 12, day, hour, min)

    # A booked appointment for this patient with another doctor.
    def book_elsewhere(starts_at, *traits)
      create(:appointment, *traits, patient: patient, availability_slot: create(:availability_slot, starts_at: starts_at))
    end

    def refusal(appointment) = appointment.errors.first&.message

    it "books a free slot for the patient", :aggregate_failures do
      appointment = described_class.book(slot: slot, patient: patient)

      expect(appointment).to be_persisted
      expect(appointment).to be_booked
      expect(appointment).to have_attributes(availability_slot: slot, patient: patient)
    end

    it "locks the slot row first, then the patient row (the same order everywhere, so no deadlock)" do
      expect(slot).to receive(:lock!).ordered.and_call_original
      expect(patient).to receive(:lock!).ordered.and_call_original

      described_class.book(slot: slot, patient: patient)
    end

    describe "BR-013: a deleted slot" do
      it "is refused", :aggregate_failures do
        slot.soft_delete!

        appointment = described_class.book(slot: slot, patient: patient)

        expect(appointment).not_to be_persisted
        expect(refusal(appointment)).to eq("This time is no longer available. Please choose another time.")
      end
    end

    describe "BR-020: a slot booked by someone else" do
      before { create(:appointment, availability_slot: slot) }

      it "is refused with the BR-020 message", :aggregate_failures do
        appointment = nil

        expect { appointment = described_class.book(slot: slot, patient: patient) }.not_to change(described_class, :count)
        expect(refusal(appointment)).to eq("This time slot was just booked by someone else. Please choose another time.")
      end

      # The validation passed in both requests; the partial unique index stops the second insert (ADR-0001).
      it "is refused with the same message when the unique index wins the race, not a 500", :aggregate_failures do
        allow_any_instance_of(described_class).to receive(:valid?).and_return(true)

        appointment = described_class.book(slot: slot, patient: patient)

        expect(appointment).not_to be_persisted
        expect(refusal(appointment)).to eq("This time slot was just booked by someone else. Please choose another time.")
      end
    end

    describe "BR-031: a slot whose appointment was cancelled" do
      it "can be booked again" do
        create(:appointment, :cancelled, availability_slot: slot)

        expect(described_class.book(slot: slot, patient: patient)).to be_persisted
      end
    end

    describe "BR-021: the slot starts in 1 hour or more" do
      it "refuses a slot that starts in 30 minutes", :aggregate_failures do
        appointment = described_class.book(slot: create(:availability_slot, starts_at: at(10, 30)), patient: patient)

        expect(appointment).not_to be_persisted
        expect(refusal(appointment))
          .to eq("You can book a time only if it starts in 1 hour or more. Please choose a later time.")
      end

      it "accepts a slot that starts in exactly 1 hour" do
        expect(described_class.book(slot: create(:availability_slot, starts_at: at(11)), patient: patient)).to be_persisted
      end
    end

    describe "BR-022: at most 3 upcoming booked appointments" do
      it "refuses a 4th one", :aggregate_failures do
        [ at(15), at(16), at(17) ].each { |time| book_elsewhere(time) }

        appointment = described_class.book(slot: slot, patient: patient)

        expect(appointment).not_to be_persisted
        expect(refusal(appointment))
          .to eq("You already have 3 upcoming appointments, the most you can have. Cancel one to book another time.")
      end

      it "does not count cancelled appointments" do
        [ at(15), at(16) ].each { |time| book_elsewhere(time) }
        book_elsewhere(at(17), :cancelled)

        expect(described_class.book(slot: slot, patient: patient)).to be_persisted
      end

      it "does not count appointments that have already started" do
        book_elsewhere(at(11))
        [ at(15), at(16) ].each { |time| book_elsewhere(time) }
        travel_to at(12)

        expect(described_class.book(slot: slot, patient: patient)).to be_persisted
      end
    end

    describe "BR-023: no two booked appointments at the same time" do
      it "refuses a slot at the time of another booked appointment, even with another doctor", :aggregate_failures do
        book_elsewhere(at(14))

        appointment = described_class.book(slot: slot, patient: patient)

        expect(appointment).not_to be_persisted
        expect(refusal(appointment)).to eq("You already have an appointment at this time. Please choose another time.")
      end

      it "allows the time of a cancelled appointment" do
        book_elsewhere(at(14), :cancelled)

        expect(described_class.book(slot: slot, patient: patient)).to be_persisted
      end
    end
  end

  # data-model.md "Cancel an appointment".
  describe "#cancel!" do
    # Tuesday 8 Dec 2026, 10:00 in Vietnam.
    before { travel_to Time.zone.local(2026, 12, 8, 10, 0) }

    def booked_at(hour) = create(:appointment, availability_slot: create(:availability_slot, starts_at: Time.zone.local(2026, 12, 8, hour)))

    it "BR-024: cancels the appointment and keeps the row", :aggregate_failures do
      appointment = booked_at(14)

      appointment.cancel!

      expect(appointment.reload).to be_cancelled
      expect(appointment.cancelled_at).to eq(Time.current)
    end

    it "locks the appointment row, so it sees a cancel that happened a moment ago" do
      appointment = booked_at(14)

      expect(appointment).to receive(:lock!).and_call_original

      appointment.cancel!
    end

    # A double click, or a second tab: the second call waits for the lock, then sees the first cancel.
    it "refuses a second cancel and keeps the first cancelled_at", :aggregate_failures do
      appointment = booked_at(14)
      appointment.cancel!
      first = appointment.reload.cancelled_at

      travel 1.minute

      expect { appointment.cancel! }.to raise_error(Appointment::AlreadyCancelled)
      expect(appointment.reload.cancelled_at).to eq(first)
    end

    describe "BR-030: only 2 hours or more before the visit" do
      it "refuses a visit that starts in less than 2 hours and keeps it booked", :aggregate_failures do
        appointment = booked_at(11)

        expect { appointment.cancel! }.to raise_error(Appointment::TooLateToCancel)
        expect(appointment.reload).to be_booked
      end

      it "accepts a visit that starts in exactly 2 hours" do
        appointment = booked_at(12)

        expect { appointment.cancel! }.to change { appointment.reload.status }.from("booked").to("cancelled")
      end

      it "tells the view whether the cancel button can be offered", :aggregate_failures do
        expect(booked_at(12)).to be_cancellable
        expect(booked_at(11)).not_to be_cancellable
        expect(booked_at(14).tap(&:cancel!)).not_to be_cancellable
      end
    end

    it "BR-031: frees the slot, so another patient can book it" do
      appointment = booked_at(14)
      appointment.cancel!

      expect(described_class.book(slot: appointment.availability_slot, patient: create(:user))).to be_persisted
    end
  end

  describe "BR-024: appointments are never deleted" do
    it "keeps a patient with appointments from being destroyed" do
      appointment = create(:appointment, availability_slot: slot)

      expect { appointment.patient.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    end
  end
end
