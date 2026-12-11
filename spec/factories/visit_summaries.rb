FactoryBot.define do
  factory :visit_summary do
    intake_form
    status { "pending" }

    trait :ready do
      status { "ready" }
      content { "Main symptom: dry cough at night." } # fake (BR-060)
    end

    trait :failed do
      status { "failed" }
      error_code { "rate_limited" }
    end
  end
end
