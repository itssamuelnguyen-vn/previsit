# A patient's booking of one availability slot (data-model.md). Rows are never deleted: cancelling sets status and
# cancelled_at, so the history stays (BR-024).
class Appointment < ApplicationRecord
  belongs_to :availability_slot
  belongs_to :patient, class_name: "User", inverse_of: :appointments

  # BR-024. Stored as strings, checked by appointments_status_check (ADR-0003). "Active" means booked.
  enum :status, { booked: "booked", cancelled: "cancelled" }, validate: true

  # ADR-0001: only for a clear message in the normal case. Two bookings at the same moment can both pass it; the
  # partial unique index index_appointments_on_slot_when_booked stops the second one, and the booking code rescues
  # ActiveRecord::RecordNotUnique outside its transaction.
  validates :availability_slot_id, uniqueness: { conditions: -> { where(status: "booked") }, message: :already_booked },
                                   if: :booked?
end
