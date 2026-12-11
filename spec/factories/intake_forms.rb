FactoryBot.define do
  factory :intake_form do
    appointment
    locale { "en" }
    # Fake answers only (BR-060).
    main_symptom { "Dry cough at night" }
    symptom_start { "4_7_days" }
    severity { 4 }
  end
end
