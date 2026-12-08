# A 30-minute time a doctor offers (BR-010). Deleting sets deleted_at (BR-013), so every query that needs
# the slots patients can see says `.active` on purpose: there is no default_scope (data-model.md).
class AvailabilitySlot < ApplicationRecord
  DURATION = 30.minutes

  belongs_to :doctor, class_name: "User", inverse_of: :availability_slots

  validates :starts_at, presence: true

  scope :active, -> { where(deleted_at: nil) }

  def ends_at = starts_at + DURATION

  def deleted? = deleted_at.present?
end
