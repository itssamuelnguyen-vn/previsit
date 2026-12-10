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
    user&.patient? || false
  end
end
