# Who may book (BR-001, BR-003). Inherits "deny everything" from ApplicationPolicy. `user` is Current.user and can be
# nil. The controller always books for Current.user, so "a patient books only for themselves" holds by construction.
class AppointmentPolicy < ApplicationPolicy
  # The booking page.
  def new?
    create?
  end

  # Only a patient books. Which slot is allowed (BR-013, BR-020 to BR-023) is checked by Appointment.book under the
  # slot and patient locks, not here: a policy answers "who", not "is it still free".
  def create?
    patient?
  end

  # "My appointments". Which appointments it lists comes from Scope.
  def index?
    patient?
  end

  # BR-003: a patient cancels only their own appointment. "Is it still 2 hours away" (BR-030) is checked by
  # Appointment#cancel! under the row lock, not here: a policy answers "who", not "when".
  def cancel?
    patient? && record.patient_id == user.id
  end

  # BR-004: the doctor's appointment page. Only the doctor of the appointment's slot; the patient never (BR-005).
  def show_to_doctor?
    slot_doctor?
  end

  # BR-052: the doctor's Retry. Not for a cancelled appointment: its summary is no longer needed. Whether the summary
  # can be retried (failed, or pending too long) is VisitSummary#retry!'s job, in the database.
  def retry_summary?
    slot_doctor? && record.booked?
  end

  class Scope < ApplicationPolicy::Scope
    # BR-003: a patient sees only their own appointments (My appointments, cancel, the intake form). Doctors see none
    # here, so every patient page answers 404 to a doctor; their appointments come from DoctorScope.
    def resolve
      user&.patient? ? scope.where(patient_id: user.id) : scope.none
    end
  end

  # BR-004: the doctor's appointment page. A doctor sees the appointments of their own slots, cancelled ones included;
  # anyone else sees none, so another doctor's appointment is a 404, never "not allowed". A separate class on purpose:
  # widening Scope would let the patient's pages find a doctor's appointment (the lesson of BookableScope).
  class DoctorScope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user&.doctor?

      scope.joins(:availability_slot).where(availability_slots: { doctor_id: user.id })
    end
  end

  private

  def patient? = user&.patient? || false

  def slot_doctor?
    (user&.doctor? && record.availability_slot.doctor_id == user.id) || false
  end
end
