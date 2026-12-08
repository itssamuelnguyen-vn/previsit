FactoryBot.define do
  factory :availability_slot do
    doctor { association :user, :doctor }
    # Tomorrow at a full hour: on the grid (BR-010), in the future and within 30 days (BR-011).
    starts_at { 1.day.from_now.change(min: 0) }

    trait :deleted do
      deleted_at { Time.current }
    end
  end
end
