# appointments: docs/architecture/data-model.md, ADR-0001, BR-020, BR-024, BR-031.
class CreateAppointments < ActiveRecord::Migration[8.1]
  def change
    create_table :appointments do |t|
      # The plain index on availability_slot_id (from references) also serves a slot's history, cancelled rows included.
      t.references :availability_slot, null: false, foreign_key: true
      t.references :patient, null: false, foreign_key: { to_table: :users } # a patient is a users row (BR-001)
      t.string :status, null: false, default: "booked" # booked or cancelled (BR-024, ADR-0003)
      t.datetime :cancelled_at

      t.timestamps
    end

    # BR-020, ADR-0001: at most one booked appointment per slot, even when two bookings run at the same time.
    # Cancelled rows are left out, so a cancelled slot can be booked again (BR-031).
    add_index :appointments, :availability_slot_id, unique: true, where: "status = 'booked'",
              name: "index_appointments_on_slot_when_booked"

    add_check_constraint :appointments, "status IN ('booked', 'cancelled')", name: "appointments_status_check"

    # A booked appointment has no cancelled_at, and a cancelled one always has it.
    add_check_constraint :appointments, "(status = 'cancelled') = (cancelled_at IS NOT NULL)",
                         name: "appointments_cancelled_at_check"
  end
end
