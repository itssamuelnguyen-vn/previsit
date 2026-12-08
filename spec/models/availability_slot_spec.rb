require "rails_helper"

# Database rules of availability_slots (data-model.md). Each example skips Ruby validations on purpose
# (update_column, save!(validate: false)), so it proves the database itself rejects the row.
RSpec.describe AvailabilitySlot, type: :model do
  let(:doctor) { create(:user, :doctor) }
  let(:nine) { 2.days.from_now.change(hour: 9, min: 0) }

  describe "BR-010: a slot starts at minute :00 or :30 (availability_slots_starts_at_check)" do
    let(:slot) { create(:availability_slot, doctor: doctor, starts_at: nine) }

    it "accepts :00 and :30", :aggregate_failures do
      expect { slot.update_column(:starts_at, nine) }.not_to raise_error
      expect { slot.update_column(:starts_at, nine.change(min: 30)) }.not_to raise_error
    end

    it "rejects any other minute" do
      expect { slot.update_column(:starts_at, nine.change(min: 15)) }
        .to raise_error(ActiveRecord::CheckViolation, /availability_slots_starts_at_check/)
    end

    # One rejected statement per example: after an error PostgreSQL aborts the whole test transaction.
    it "rejects seconds" do
      expect { slot.update_column(:starts_at, nine.change(sec: 1)) }
        .to raise_error(ActiveRecord::CheckViolation, /availability_slots_starts_at_check/)
    end

    it "rejects microseconds" do
      expect { slot.update_column(:starts_at, nine.change(usec: 1)) }
        .to raise_error(ActiveRecord::CheckViolation, /availability_slots_starts_at_check/)
    end
  end

  describe "BR-012: one doctor's active slots cannot overlap (partial unique index)" do
    before { create(:availability_slot, doctor: doctor, starts_at: nine) }

    it "rejects a second active slot at the same time" do
      expect { build(:availability_slot, doctor: doctor, starts_at: nine).save!(validate: false) }
        .to raise_error(ActiveRecord::RecordNotUnique, /index_availability_slots_on_doctor_id_and_starts_at_active/)
    end

    it "allows another doctor at the same time" do
      expect { create(:availability_slot, starts_at: nine) }.not_to raise_error
    end
  end

  describe "BR-013: a deleted slot stays in the table and frees its time" do
    let!(:deleted) { create(:availability_slot, :deleted, doctor: doctor, starts_at: nine) }

    it "lets the doctor create a new slot at the time of a deleted one" do
      expect { create(:availability_slot, doctor: doctor, starts_at: nine) }.not_to raise_error
    end

    it "is left out of .active, which patients and booking use" do
      active = create(:availability_slot, doctor: doctor, starts_at: nine + 1.hour)

      expect(described_class.active).to contain_exactly(active)
    end
  end

  describe "BR-014: times are stored in UTC and read in Asia/Ho_Chi_Minh" do
    # `nine` is 09:00 in Time.zone. The raw column value shows what PostgreSQL really holds.
    let!(:slot) { create(:availability_slot, doctor: doctor, starts_at: nine) }

    it "stores 09:00 Vietnam time as 02:00 UTC", :aggregate_failures do
      stored_hour = described_class.where(id: slot.id).pick(Arel.sql("EXTRACT(HOUR FROM starts_at)::int"))

      expect(stored_hour).to eq(2)
      expect(slot.reload.starts_at.strftime("%H:%M %Z")).to eq("09:00 +07")
    end
  end

  describe "a doctor with slots" do
    it "cannot be destroyed, so slots and their appointment history are never lost" do
      create(:availability_slot, doctor: doctor)

      expect { doctor.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    end
  end
end
