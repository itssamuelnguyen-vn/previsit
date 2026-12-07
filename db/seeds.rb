# Fake demo data (BR-002: doctor accounts come only from this script in v1.0).
# Safe to run many times: records are found by email first and created only when missing.
# Existing records are not updated, so changing a value here does not change rows that already exist.
#
# Production runs only on purpose: SEED_DEMO=1 DEMO_PASSWORD=... bin/rails db:seed

if Rails.env.production? && ENV["SEED_DEMO"] != "1"
  puts "Seeds skipped in production. Set SEED_DEMO=1 (and DEMO_PASSWORD) to load demo data."
  return
end

DEMO_PASSWORD =
  if Rails.env.production?
    ENV["DEMO_PASSWORD"].presence || raise("DEMO_PASSWORD must be set to seed demo data in production")
  else
    "password"
  end

doctors = [
  { email_address: "doctor1@example.com", display_name: "Dr. Lan Pham (demo)",  specialty: "General practice", bio: "Fake demo doctor." },
  { email_address: "doctor2@example.com", display_name: "Dr. Minh Tran (demo)", specialty: "Pediatrics",       bio: "Fake demo doctor." },
  { email_address: "doctor3@example.com", display_name: "Dr. Hoa Vo (demo)",    specialty: "Dermatology",      bio: nil }
]

patients = %w[patient1@example.com patient2@example.com]

ActiveRecord::Base.transaction do
  doctors.each do |attrs|
    user = User.find_or_create_by!(email_address: attrs[:email_address]) do |u|
      u.password = DEMO_PASSWORD
      u.role = "doctor"
      u.confirmed_at = Time.current # BR-002: demo accounts are confirmed
    end

    DoctorProfile.find_or_create_by!(user: user) do |profile|
      profile.display_name = attrs[:display_name]
      profile.specialty = attrs[:specialty]
      profile.bio = attrs[:bio]
    end
  end

  patients.each do |email|
    User.find_or_create_by!(email_address: email) do |u|
      u.password = DEMO_PASSWORD
      u.role = "patient"
      u.confirmed_at = Time.current
    end
  end
end

puts "Seeds: #{User.doctor.count} doctors (#{DoctorProfile.count} profiles), #{User.patient.count} patients."
