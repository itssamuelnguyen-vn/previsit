FactoryBot.define do
  factory :user do
    sequence(:email_address) { |n| "user#{n}@example.com" }
    password { "fixture-pass-123" } # TEST FIXTURE ONLY — not a real secret
    role { "patient" }
    confirmed_at { Time.current }

    trait :doctor do
      role { "doctor" }
    end

    trait :unconfirmed do
      confirmed_at { nil }
    end
  end
end
