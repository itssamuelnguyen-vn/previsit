FactoryBot.define do
  factory :doctor_profile do
    user { association :user, :doctor }
    sequence(:display_name) { |n| "Dr. Test #{n}" }
    specialty { "General practice" }
    bio { "Fake doctor for tests." }
  end
end
