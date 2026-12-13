module AccountHelper
  # M11, BR-065: the name on a patient's account button: the display name when it is set, otherwise the part of the
  # email before "@", so the header never prints the full email. The full email is in the menu and in the button's
  # accessible name. Slim escapes it, as everything shown with "=".
  def patient_short_name(user)
    user.display_name.presence || user.email_address.split("@").first
  end

  # The account button's accessible name. It holds the full email, and the visible name (WCAG 2.5.3): the part before
  # "@" is already inside the email; a display name is added in front of it.
  def account_menu_label(user)
    if user.display_name.present?
      t("layout.account_menu_named", name: user.display_name, email: user.email_address)
    else
      t("layout.account_menu", email: user.email_address)
    end
  end

  # M11: the letter in the account circle. The first letter or digit, skipping punctuation ("_minh" -> "M"), taken as a
  # whole grapheme (\X) so a letter written with a combining accent keeps it ("a" + U+0301 -> "Á", not "A").
  # Ruby's upcase knows Vietnamese ("đ" -> "Đ"). Decorative only: the name is next to it.
  def account_initial(name)
    (name[/(?=[\p{L}\p{N}])\X/] || name[/\X/]).to_s.upcase
  end

  # Header label for a doctor: the name (with the title) when the profile has one, otherwise the email.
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
