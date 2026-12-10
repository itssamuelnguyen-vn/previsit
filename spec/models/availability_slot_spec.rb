require "rails_helper"

# Two kinds of rules (data-model.md):
# - Database rules: these examples skip Ruby validations on purpose (update_column, save!(validate: false)), so they
#   prove PostgreSQL itself rejects the row.
# - Ruby rules ("validations", #save_unless_overlapping, #soft_delete!): a clear form error, or what PostgreSQL
#   cannot check at all (the doctor's role, "now").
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

  describe ".bookable: the slots a patient can book now" do
    before { travel_to Time.zone.local(2026, 12, 8, 10, 0) } # Tuesday 8 Dec 2026, 10:00 in Vietnam

    def slot_at(hour, min = 0, *traits) = create(:availability_slot, *traits, starts_at: Time.zone.local(2026, 12, 8, hour, min))

    it "has free, active slots that start in 1 hour or more (BR-021)" do
      free = slot_at(11)
      slot_at(10, 30) # starts in 30 minutes

      expect(described_class.bookable).to contain_exactly(free)
    end

    it "leaves out deleted slots (BR-013) and booked slots (BR-020)" do
      slot_at(12, 0, :deleted)
      create(:appointment, availability_slot: slot_at(13))

      expect(described_class.bookable).to be_empty
    end

    it "keeps a slot whose appointment was cancelled (BR-031)" do
      slot = slot_at(14)
      create(:appointment, :cancelled, availability_slot: slot)

      expect(described_class.bookable).to contain_exactly(slot)
    end
  end

  describe "a doctor with slots" do
    it "cannot be destroyed, so slots and their appointment history are never lost" do
      create(:availability_slot, doctor: doctor)

      expect { doctor.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    end
  end

  describe "validations" do
    # A fixed "now" makes the edges exact: Tuesday 8 Dec 2026, 10:00 in Vietnam.
    before { travel_to Time.zone.local(2026, 12, 8, 10, 0) }

    def slot_at(*time_parts) = build(:availability_slot, doctor: doctor, starts_at: Time.zone.local(*time_parts))

    describe "BR-010: a slot starts on the hour or half hour" do
      it "rejects any other minute", :aggregate_failures do
        slot = slot_at(2026, 12, 9, 9, 15)

        expect(slot).not_to be_valid
        expect(slot.errors.messages_for(:starts_at))
          .to eq([ "A time slot starts on the hour or half hour, for example 09:00 or 09:30." ])
      end

      it "rejects seconds" do
        expect(slot_at(2026, 12, 9, 9, 0, 1)).not_to be_valid
      end
    end

    describe "BR-011: a slot is in the future and at most 30 days ahead" do
      it "rejects a start that is not after now", :aggregate_failures do
        slot = slot_at(2026, 12, 8, 10, 0)

        expect(slot).not_to be_valid
        expect(slot.errors.messages_for(:starts_at)).to eq([ "This time has already passed. Please choose a later time." ])
      end

      it "accepts the next half hour" do
        expect(slot_at(2026, 12, 8, 10, 30)).to be_valid
      end

      it "accepts the last half hour of the 30th day (Vietnam time)" do
        expect(slot_at(2027, 1, 7, 23, 30)).to be_valid
      end

      it "rejects the 31st day", :aggregate_failures do
        slot = slot_at(2027, 1, 8, 0, 0)

        expect(slot).not_to be_valid
        expect(slot.errors.messages_for(:starts_at)).to eq([ "You can add time slots up to 30 days ahead." ])
      end

      it "shows only one error when a time breaks two rules" do
        slot = slot_at(2026, 12, 8, 9, 15) # off the grid and in the past

        slot.valid?
        expect(slot.errors.messages_for(:starts_at).size).to eq(1)
      end
    end

    describe "BR-011: only a doctor offers time slots" do
      it "rejects a patient as the doctor", :aggregate_failures do
        slot = build(:availability_slot, doctor: build(:user), starts_at: Time.zone.local(2026, 12, 9, 9, 0))

        expect(slot).not_to be_valid
        expect(slot.errors.messages_for(:doctor)).to eq([ "must be a doctor" ])
      end
    end
  end

  describe "BR-012: #save_unless_overlapping" do
    before { create(:availability_slot, doctor: doctor, starts_at: nine) }

    it "returns false with a form error when the doctor already has a slot then, not a 500", :aggregate_failures do
      slot = build(:availability_slot, doctor: doctor, starts_at: nine)

      expect(slot.save_unless_overlapping).to be(false)
      expect(slot.errors.messages_for(:starts_at)).to eq([ "You already have a time slot at this time." ])
      expect(slot).not_to be_persisted
    end

    it "saves a slot at a free time", :aggregate_failures do
      slot = build(:availability_slot, doctor: doctor, starts_at: nine + 30.minutes)

      expect(slot.save_unless_overlapping).to be(true)
      expect(slot).to be_persisted
    end
  end

  describe "BR-013: #soft_delete!" do
    let(:slot) { create(:availability_slot, doctor: doctor, starts_at: nine) }

    it "sets deleted_at and keeps the row", :aggregate_failures do
      freeze_time do
        slot.soft_delete!

        expect(slot.reload.deleted_at).to eq(Time.current)
      end
    end

    it "locks the slot row first, the same lock booking takes" do
      expect(slot).to receive(:lock!).and_call_original

      slot.soft_delete!
    end

    it "keeps the first deleted_at when called twice (a double click)" do
      slot.soft_delete!
      first = slot.reload.deleted_at

      travel 1.minute
      slot.soft_delete!

      expect(slot.reload.deleted_at).to eq(first)
    end

    it "refuses a slot with a booked appointment and leaves it active", :aggregate_failures do
      create(:appointment, availability_slot: slot)

      expect { slot.soft_delete! }.to raise_error(AvailabilitySlot::HasBooking)
      expect(slot.reload).not_to be_deleted
    end

    it "deletes a slot whose appointments are all cancelled (BR-031)" do
      create(:appointment, :cancelled, availability_slot: slot)

      expect { slot.soft_delete! }.to change { slot.reload.deleted? }.from(false).to(true)
    end

    it "works on a slot whose time has passed (BR-011 checks only new slots)" do
      slot
      travel 3.days

      expect { slot.soft_delete! }.to change { slot.reload.deleted? }.from(false).to(true)
    end
  end
end
