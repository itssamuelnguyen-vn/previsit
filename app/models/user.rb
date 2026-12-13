class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_one :doctor_profile, dependent: :destroy
  has_many :availability_slots, foreign_key: :doctor_id, inverse_of: :doctor, dependent: :restrict_with_exception
  # BR-024: appointments stay for history, so a patient who has any cannot be destroyed.
  has_many :appointments, foreign_key: :patient_id, inverse_of: :patient, dependent: :restrict_with_exception

  # BR-001. Stored as strings, checked by users_role_check (ADR-0003).
  enum :role, { patient: "patient", doctor: "doctor" }, validate: true

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  # BR-065: NFC first, so a name typed on macOS or iOS (letters plus combining accents) is stored and counted like the
  # same name typed elsewhere; then spaces trimmed ([[:space:]] includes Unicode spaces, which String#strip leaves);
  # a blank name is nil, "not set".
  normalizes :display_name, with: ->(name) { name.unicode_normalize(:nfc).gsub(/\A[[:space:]]+|[[:space:]]+\z/, "").presence }

  # BR-065. Cc: control characters (new line, tab, NUL). Cf: invisible format characters, such as a zero-width space
  # or U+202E, which turns the text after it right to left and can make a name look like another one. Emoji joined
  # with U+200D (ZWJ, a Cf) are refused too; a single emoji is fine. The length is in characters after NFC, as
  # users_display_name_check counts it.
  validates :display_name, length: { maximum: 40 },
                           format: { without: /[\p{Cc}\p{Cf}]/, message: :invisible_characters }, allow_nil: true

  # BR-006, BR-007. No uniqueness validation: its "has already been taken" message would tell
  # anyone that an email has an account. The unique index on email_address keeps one account
  # per email (emails are lowercased first, so letter case does not matter).
  validates :email_address, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  # BR-006. Passwords at least 8 characters long that people pick most often, compared without letter case. Shorter
  # ones are already refused by the length rule. A short list on purpose: it stops the obvious guesses, not every
  # weak password.
  COMMON_PASSWORDS = %w[
    12345678 123456789 1234567890 12341234 87654321 11111111 00000000 88888888 66666666
    password password1 password123 qwertyuiop qwerty123 1q2w3e4r 1qaz2wsx abcd1234 abc12345
    iloveyou admin123 welcome1 matkhau123 anhyeuem
  ].to_set.freeze

  # has_secure_password already requires a password on create and caps it at 72 bytes.
  validates :password, length: { minimum: 8 }, allow_nil: true
  # Only when the length is fine, so a short password gets one message, not two.
  validate :password_not_blank_or_common, if: -> { password.to_s.length >= 8 }

  # BR-007, ADR-0005: signed, not stored, valid 24 hours. Confirming changes confirmed_at,
  # so a token works only once.
  generates_token_for :email_confirmation, expires_in: 24.hours do
    [ email_address, confirmed_at ]
  end

  # BR-065: a shared demo patient (DemoAccounts), whose display name is read-only.
  def demo_account?
    DemoAccounts.include?(email_address)
  end

  def confirmed?
    confirmed_at.present?
  end

  def confirm!
    update!(confirmed_at: Time.current)
  end

  private

  # All spaces passes has_secure_password (it only refuses an empty string) and the length rule. [[:space:]] also
  # matches Unicode spaces, which String#strip leaves.
  def password_not_blank_or_common
    if password.match?(/\A[[:space:]]+\z/)
      errors.add(:password, :only_spaces)
    elsif COMMON_PASSWORDS.include?(password.downcase)
      errors.add(:password, :too_common)
    end
  end
end
