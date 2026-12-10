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

  describe "BR-024: appointments are never deleted" do
    it "keeps a patient with appointments from being destroyed" do
      appointment = create(:appointment, availability_slot: slot)

      expect { appointment.patient.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    end
  end
end
