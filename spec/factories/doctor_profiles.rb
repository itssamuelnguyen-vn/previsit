FactoryBot.define do
  factory :doctor_profile do
    user { association :user, :doctor }
    sequence(:display_name) { |n| "Test Doctor #{n}" }
    specialty { "general_practice" }
    bio { "Fake doctor for tests." }
  end
end
