# A 30-minute time a doctor offers (BR-010). Deleting sets deleted_at (BR-013), so every query that needs
# the slots patients can see says `.active` on purpose: there is no default_scope (data-model.md).
class AvailabilitySlot < ApplicationRecord
  DURATION = 30.minutes
  DAYS_AHEAD = 30 # BR-011
  # The 48 starts of a day on the grid (BR-010): "00:00", "00:30", ... "23:30". ClinicHours picks its rows from it.
  START_TIMES = (0...48).map { |i| format("%02d:%02d", i / 2, (i % 2) * 30) }.freeze

  # BR-013: a slot with a booked appointment cannot be deleted.
  class HasBooking < StandardError; end

  belongs_to :doctor, class_name: "User", inverse_of: :availability_slots
  # Slots are soft deleted, never destroyed; restrict keeps an appointment's slot from disappearing (BR-024).
  has_many :appointments, dependent: :restrict_with_exception
  # At most one (BR-020, the partial unique index). Preload it to show "Booked" without a query per slot.
  has_one :booked_appointment, -> { booked }, class_name: "Appointment", inverse_of: false

  validates :starts_at, presence: true
  validate :doctor_must_be_doctor
  validate :starts_at_on_grid
  # Only new slots: an existing slot must stay valid after its time has passed, or soft_delete! would fail.
  validate :starts_at_within_booking_window, on: :create

  scope :active, -> { where(deleted_at: nil) }
  # What a patient can book now: active (BR-013), with no booked appointment (BR-020; a cancelled one frees the slot,
  # BR-031), and starting in 1 hour or more (BR-021). Appointment.book checks all of this again under the locks.
  scope :bookable, lambda {
    active.where(starts_at: Appointment::MIN_NOTICE.from_now..)
          .where.not(id: Appointment.booked.select(:availability_slot_id))
  }

  # BR-011: a slot can be opened at this time (after now, until the end of the 30th day). The Schedule page offers
  # "open" only for such cells; the validation below checks it again.
  def self.openable_at?(starts_at) = starts_at > Time.current && starts_at <= last_openable_time

  # The end of the 30th day in Asia/Ho_Chi_Minh (Time.zone), BR-011 (decided 2026-12-07).
  def self.last_openable_time = (Time.zone.today + DAYS_AHEAD).end_of_day

  def ends_at = starts_at + DURATION

  def deleted? = deleted_at.present?

  # For the Schedule page; uses the preloaded booked_appointment. soft_delete! checks again under the lock (BR-013).
  def booked? = booked_appointment.present?

  # BR-012. The partial unique index is the only overlap check: no uniqueness validation (ADR-0001), because two
  # requests could both pass it. Returns true or false like `save`, so a lost race is a form error, not a 500.
  # Do not call it inside a transaction: after the error PostgreSQL refuses every later query in that transaction.
  def save_unless_overlapping
    save
  rescue ActiveRecord::RecordNotUnique
    errors.add(:starts_at, :overlap)
    false
  end

  # BR-013. with_lock = a transaction + `SELECT ... FOR UPDATE` on this row, which also reloads it. Booking takes
  # the same lock first, so a delete and a booking run one after the other (data-model.md, "Delete a slot"): the
  # check below sees an appointment booked a moment ago. Raises HasBooking when the slot has a booked appointment.
  def soft_delete!
    with_lock do
      next if deleted? # already deleted by a parallel request: keep its time
      raise HasBooking if appointments.booked.exists?

      update!(deleted_at: Time.current)
    end
  end

  private

  # A check constraint cannot look at the users table, so this rule lives in Ruby only (like DoctorProfile).
  def doctor_must_be_doctor
    return if doctor.nil? # belongs_to already adds "must exist"

    errors.add(:doctor, :not_a_doctor) unless doctor.doctor?
  end

  # BR-010. The check constraint stays as the real guard; this gives a readable message first. It is checked
  # in UTC, like the constraint: Vietnam is UTC+7, a whole number of hours, so :00 and :30 are the same there.
  def starts_at_on_grid
    return if starts_at.nil?

    utc = starts_at.utc
    errors.add(:starts_at, :off_grid) unless [ 0, 30 ].include?(utc.min) && utc.sec.zero? && utc.usec.zero?
  end

  # BR-011 (decided 2026-12-07): after now, and until the end of the 30th day in Asia/Ho_Chi_Minh (Time.zone).
  # PostgreSQL cannot check this: a check constraint with now() would turn true rows false as time passes.
  def starts_at_within_booking_window
    return if starts_at.nil? || errors.include?(:starts_at) # one error per field (docs/design/README.md)

    if starts_at <= Time.current
      errors.add(:starts_at, :in_the_past)
    elsif starts_at > self.class.last_openable_time
      errors.add(:starts_at, :too_far_ahead, days: DAYS_AHEAD)
    end
  end
end
