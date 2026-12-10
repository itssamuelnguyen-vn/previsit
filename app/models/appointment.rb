# A patient's booking of one availability slot (data-model.md). Rows are never deleted: cancelling sets status and
# cancelled_at, so the history stays (BR-024).
class Appointment < ApplicationRecord
  MIN_NOTICE = 1.hour # BR-021: a slot can be booked only if it starts in 1 hour or more
  MAX_UPCOMING = 3    # BR-022: at most 3 upcoming booked appointments per patient

  belongs_to :availability_slot
  belongs_to :patient, class_name: "User", inverse_of: :appointments

  # BR-024. Stored as strings, checked by appointments_status_check (ADR-0003). "Active" means booked.
  enum :status, { booked: "booked", cancelled: "cancelled" }, validate: true

  # Booked appointments whose slot has not started yet (BR-022).
  scope :upcoming, -> { booked.joins(:availability_slot).where(availability_slots: { starts_at: Time.current.. }) }

  # ADR-0001: only for a clear message in the normal case. Two bookings at the same moment can both pass it; the
  # partial unique index index_appointments_on_slot_when_booked stops the second one, and .book rescues
  # ActiveRecord::RecordNotUnique outside its transaction.
  validates :availability_slot_id, uniqueness: { conditions: -> { where(status: "booked") }, message: :already_booked },
                                   if: :booked?

  # Books the slot for the patient (data-model.md, "Book a slot"). Returns the appointment: persisted when booked,
  # otherwise not saved and with one error that says why (BR-013, BR-020 to BR-023).
  def self.book(slot:, patient:)
    new(availability_slot: slot, patient: patient).tap(&:book)
  end

  def book
    transaction do
      # Slot first, then patient, everywhere (soft_delete! locks the slot too): the same order means no deadlock.
      # lock! is `SELECT ... FOR UPDATE` and reloads the row, so the checks below see what a request that held the
      # lock before us did: a delete (BR-013), a booking (BR-020), or this patient's other booking (BR-022, BR-023).
      availability_slot.lock!
      patient.lock!
      save if booking_allowed?
    end
    persisted?
  rescue ActiveRecord::RecordNotUnique
    # Outside the transaction: after this error PostgreSQL refuses every later query in it (ADR-0001).
    errors.add(:availability_slot_id, :already_booked)
    false
  end

  private

  # BR-020 is not here: the uniqueness validation (message) and the partial unique index (guard) handle it on save.
  def booking_allowed?
    slot = availability_slot

    if slot.deleted?
      errors.add(:base, :slot_unavailable)
    elsif slot.starts_at < MIN_NOTICE.from_now
      errors.add(:base, :too_soon)
    elsif patient_booked_at?(slot.starts_at)
      errors.add(:base, :same_time)
    elsif patient.appointments.upcoming.count >= MAX_UPCOMING
      errors.add(:base, :too_many, count: MAX_UPCOMING)
    end

    errors.empty?
  end

  # BR-023. Every slot is 30 minutes on the same grid (BR-010), so two slots overlap only when they start together.
  def patient_booked_at?(starts_at)
    patient.appointments.booked.joins(:availability_slot).exists?(availability_slots: { starts_at: starts_at })
  end
end
