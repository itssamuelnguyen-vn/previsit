class DoctorProfile < ApplicationRecord
  belongs_to :user

  # Stored as a code, checked by doctor_profiles_specialty_check (ADR-0003). The name a person reads comes from the
  # locale files (`specialties.<code>`, AccountHelper#specialty_name), so it follows the page's language.
  enum :specialty, { general_practice: "general_practice", pediatrics: "pediatrics", dermatology: "dermatology" },
       validate: true

  validates :display_name, presence: true
  validate :user_must_be_doctor

  private

  # A check constraint cannot look at the users table, so this rule lives in Ruby only (data-model.md).
  def user_must_be_doctor
    return if user.nil? # belongs_to already adds "must exist"

    errors.add(:user, :not_a_doctor) unless user.doctor?
  end
end
