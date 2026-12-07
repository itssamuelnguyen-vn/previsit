module AccountHelper
  # Header label: a doctor's display name when the profile has one, otherwise the email.
  # Patients have no name column yet (PRD "Later").
  def account_name(user)
    (user.doctor_profile&.display_name if user.doctor?).presence || user.email_address
  end
end
