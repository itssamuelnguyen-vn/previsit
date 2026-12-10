FactoryBot.define do
  factory :appointment do
    availability_slot
    patient { association :user } # the user factory's default role is patient
    status { "booked" }

    # BR-024: a cancelled appointment always has cancelled_at (appointments_cancelled_at_check).
    trait :cancelled do
      status { "cancelled" }
      cancelled_at { Time.current }
    end
  end
end
