module AccountHelper
  # Header label: a doctor's name (with the title) when the profile has one, otherwise the email.
  # Patients have no name column yet (PRD "Later").
  def account_name(user)
    name = user.doctor_profile&.display_name if user.doctor?
    name.present? ? doctor_name(name) : user.email_address
  end

  # display_name is stored without a title; the title depends on the language: "Dr. Lan Pham", "BS. Lan Pham".
  def doctor_name(display_name)
    t("doctor_name", name: display_name)
  end

  # "general_practice" -> "General practice" / "Đa khoa" (doctor_profiles.specialty holds the code).
  def specialty_name(code)
    t("specialties.#{code}")
  end

  # The letters in a doctor's avatar: "Lan Pham (demo)" -> "LP". Decorative only (the name is next to it).
  def doctor_initials(display_name)
    display_name.scan(/\p{L}+/).first(2).map { |word| word[0].upcase }.join
  end
end
