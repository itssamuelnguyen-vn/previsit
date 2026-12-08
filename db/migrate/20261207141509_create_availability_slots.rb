# availability_slots: docs/architecture/data-model.md, BR-010 to BR-013.
class CreateAvailabilitySlots < ActiveRecord::Migration[8.1]
  def change
    create_table :availability_slots do |t|
      # A doctor is a users row (BR-001). The plain index also covers deleted slots and the foreign key check.
      t.references :doctor, null: false, foreign_key: { to_table: :users }
      t.datetime :starts_at, null: false # UTC (BR-014); the end is always starts_at + 30 minutes (BR-010)
      t.datetime :deleted_at              # soft delete (BR-013)

      t.timestamps
    end

    # BR-012: no two active slots of one doctor start at the same time. On the 30-minute grid this means no overlap.
    # Deleted slots are left out, so the doctor can create a new slot at the time of a deleted one (BR-013).
    add_index :availability_slots, %i[doctor_id starts_at], unique: true, where: "deleted_at IS NULL",
              name: "index_availability_slots_on_doctor_id_and_starts_at_active"

    # BR-010: starts at minute :00 or :30, with no seconds or microseconds.
    add_check_constraint :availability_slots,
                         "EXTRACT(MINUTE FROM starts_at) IN (0, 30) AND EXTRACT(SECOND FROM starts_at) = 0",
                         name: "availability_slots_starts_at_check"
  end
end
