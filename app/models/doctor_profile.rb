class DoctorProfile < ApplicationRecord
  belongs_to :user

  validates :display_name, :specialty, presence: true
  validate :user_must_be_doctor

  private

  # A check constraint cannot look at the users table, so this rule lives in Ruby only (data-model.md).
  def user_must_be_doctor
    return if user.nil? # belongs_to already adds "must exist"

    errors.add(:user, "must be a doctor") unless user.doctor?
  end
end
