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

  # BR-006, BR-007. No uniqueness validation: its "has already been taken" message would tell
  # anyone that an email has an account. The unique index on email_address keeps one account
  # per email (emails are lowercased first, so letter case does not matter).
  validates :email_address, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  # has_secure_password already requires a password on create and caps it at 72 bytes.
  validates :password, length: { minimum: 8 }, allow_nil: true

  # BR-007, ADR-0005: signed, not stored, valid 24 hours. Confirming changes confirmed_at,
  # so a token works only once.
  generates_token_for :email_confirmation, expires_in: 24.hours do
    [ email_address, confirmed_at ]
  end

  def confirmed?
    confirmed_at.present?
  end

  def confirm!
    update!(confirmed_at: Time.current)
  end
end
