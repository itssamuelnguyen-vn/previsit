# Who may create, see and delete availability slots (BR-011, BR-013). Inherits "deny everything" from
# ApplicationPolicy, so only what is defined here is allowed. `user` is Current.user and can be nil.
class AvailabilitySlotPolicy < ApplicationPolicy
  # The Schedule page is for doctors only. Which slots it shows comes from Scope.
  def index?
    doctor?
  end

  # BR-011: only a doctor creates slots. `record` is the class here (no slot exists yet), so it is not used.
  def create?
    doctor?
  end

  # BR-013: a doctor deletes only their own slots. "No active appointment" is checked when the slot is deleted,
  # under a lock, not here: a policy answers "who", not "is it still free".
  def destroy?
    doctor? && record.doctor_id == user.id
  end

  class Scope < ApplicationPolicy::Scope
    # The Schedule page: a doctor sees their own slots, deleted ones included (the controller adds `.active`).
    # Anyone else sees none for now; which slots a patient may book comes with the booking PR.
    def resolve
      user&.doctor? ? scope.where(doctor_id: user.id) : scope.none
    end
  end

  private

  def doctor? = user&.doctor? || false
end
