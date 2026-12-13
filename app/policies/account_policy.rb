# The patient's Account page (BR-065). `record` is the signed-in user, `user` is Current.user (nil when signed out).
# Inherits "deny everything" from ApplicationPolicy.
class AccountPolicy < ApplicationPolicy
  def show?
    own_patient_account?
  end

  # Shared demo patients (DemoAccounts) are read-only: every visitor uses them, so a name set by one visitor would be
  # shown to the next.
  def update?
    own_patient_account? && !record.demo_account?
  end

  # The controller finds the account through this scope, so a doctor gets a 404 (the record is "not found" for them),
  # as for other people's records (#38, #50), not a redirect with "not allowed".
  class Scope < ApplicationPolicy::Scope
    def resolve
      user&.patient? ? scope.where(id: user.id) : scope.none
    end
  end

  private

  def own_patient_account?
    (user&.patient? && record.id == user.id) || false
  end
end
