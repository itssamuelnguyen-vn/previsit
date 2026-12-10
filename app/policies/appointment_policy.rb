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

  class Scope < ApplicationPolicy::Scope
    # BR-003: a patient sees only their own appointments. Doctors see theirs with the doctor schedule (F-06, v0.2,
    # BR-004); until then they see none, so any appointment id is a 404 for them.
    def resolve
      user&.patient? ? scope.where(patient_id: user.id) : scope.none
    end
  end

  private

  def patient? = user&.patient? || false
end
