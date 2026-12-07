class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_one :doctor_profile, dependent: :destroy

  # BR-001. Stored as strings, checked by users_role_check (ADR-0003).
  enum :role, { patient: "patient", doctor: "doctor" }, validate: true

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  # BR-006. Emails are normalized to lowercase first, so uniqueness ignores letter case.
  # The unique index on email_address still guards against two requests at the same time.
  validates :email_address, presence: true, uniqueness: true,
                            format: { with: URI::MailTo::EMAIL_REGEXP }
  # has_secure_password already requires a password on create and caps it at 72 bytes.
  validates :password, length: { minimum: 8 }, allow_nil: true
end
