class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_one :doctor_profile, dependent: :destroy

  # BR-001. Stored as strings, checked by users_role_check (ADR-0003).
  enum :role, { patient: "patient", doctor: "doctor" }, validate: true

  normalizes :email_address, with: ->(e) { e.strip.downcase }
end
