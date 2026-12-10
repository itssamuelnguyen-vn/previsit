# Who may open, send and read an intake form (BR-003). Inherits "deny everything" from ApplicationPolicy. `user` is
# Current.user and can be nil. The controller loads the appointment through AppointmentPolicy::Scope first, so
# another patient's appointment is already a 404; this is the second layer.
class IntakeFormPolicy < ApplicationPolicy
  # The form page. Whether the form can still be sent (BR-043, BR-045) is checked by IntakeForm.submit under the
  # appointment lock, not here: a policy answers "who", not "when".
  def new?
    own_appointment?
  end

  def create?
    own_appointment?
  end

  # Doctors read forms on their appointment page (v0.2 PR 3, BR-004); until then only the patient.
  def show?
    own_appointment?
  end

  private

  def own_appointment?
    (user&.patient? && record.appointment.patient_id == user.id) || false
  end
end
