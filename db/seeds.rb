# Fake demo data (BR-002: doctor accounts come only from this script in v1.0).
# Safe to run many times: records are found by email first and created only when missing.
# Existing records are not updated, so changing a value here does not change rows that already exist. Nothing is
# ever deleted. In production it runs at every boot (bin/docker-entrypoint, SEED_DEMO=1).
# A new DEMO_PASSWORD therefore reaches only accounts created after it: the existing demo accounts keep the old one
# until the data is reset (M5, the nightly reset).
#
# Production runs only on purpose: SEED_DEMO=1 DEMO_PASSWORD=... bin/rails db:seed

if Rails.env.production? && ENV["SEED_DEMO"] != "1"
  puts "Seeds skipped in production. Set SEED_DEMO=1 (and DEMO_PASSWORD) to load demo data."
  return
end

seeds_started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

DEMO_PASSWORD =
  if Rails.env.production?
    ENV["DEMO_PASSWORD"].presence || raise("DEMO_PASSWORD must be set to seed demo data in production")
  else
    "previsit-demo-2026" # development only; "password" is now refused (BR-006). The demo sign-in button needs none.
  end

doctors = [
  { email_address: "doctor1@example.com", display_name: "Lan Pham (demo)",  specialty: "general_practice", bio: "Fake demo doctor." },
  { email_address: "doctor2@example.com", display_name: "Minh Tran (demo)", specialty: "pediatrics",       bio: "Fake demo doctor." },
  { email_address: "doctor3@example.com", display_name: "Hoa Vo (demo)",    specialty: "dermatology",      bio: nil }
]

# The demo patients and their display names (BR-065) come from DemoAccounts, the same list that makes them read-only.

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

  DemoAccounts::PATIENTS.each do |email, display_name|
    User.find_or_create_by!(email_address: email) do |u|
      u.password = DEMO_PASSWORD
      u.role = "patient"
      u.confirmed_at = Time.current
      u.display_name = display_name
    end
  end
end

# Free times for every doctor, so a visitor can book right after db:seed:replant: from tomorrow to the 14th day,
# Monday to Friday, at 09:00, 09:30, 14:00 and 14:30 (inside the 30 days of BR-011). Counted from today; existing
# slots are kept.
FREE_TIMES = %w[09:00 09:30 14:00 14:30].freeze

ActiveRecord::Base.transaction do
  User.doctor.find_each do |doctor|
    (1..14).map { Time.zone.today + it }.reject { it.saturday? || it.sunday? }.each do |day|
      FREE_TIMES.each do |time|
        hour, min = time.split(":").map(&:to_i)
        AvailabilitySlot.active.find_or_create_by!(doctor: doctor, starts_at: day.in_time_zone.change(hour: hour, min: min))
      end
    end
  end
end

# v0.2: demo appointments for Lan Pham's appointment page, ready and failed, so it can be shown with no API
# key. Times are counted from today (two and three days ahead, 07:00 to 08:30, apart from the free times). patient1,
# the demo login, gets 2 upcoming appointments so a visitor can still book a third (BR-022); patient2, background
# data only, gets the maximum of 3. Run
# twice on one day, nothing is duplicated; run again days later, new days get new demo appointments.
# Forms and summaries are created directly, not through IntakeForm.submit, so no job is enqueued and the LLM is
# never called. Pressing "Try again" on one of them does call it, when a key is set. Summaries have the v0.2 format
# (BR-053): the digest line is made by code from the answers (IntakeForm#digest), and the AI writes only 1 to 4 "•"
# points from the patient's own words (other_notes). The VI story is typed the way many patients type: no accents,
# rambling, with red flags in it (BR-054). patient2's EN form has a story and AI points; patient1's EN form has no
# story, so its summary is ready with no AI text, as the job leaves it (no LLM call). The patients' answers are fake
# (BR-060).
DEMO_APPOINTMENTS = [
  { days: 2, time: "07:00", patient: "patient2@example.com", summary: :ready, locale: "vi",
    answers: { main_symptom: "Đau ngực nhẹ khi leo cầu thang, kèm ho khan về đêm", symptom_start: "4_7_days", severity: 5,
               current_medicines: "Paracetamol", allergies: "Penicillin",
               other_notes: "hom truoc di lam ve leo 3 tang cau thang thi thay tuc nguc voi hoi kho tho, ngoi nghi tam " \
                            "5 phut thi do. dem nam ho khan nhieu lam, ngu khong ngon. me toi bi benh tim nen toi hoi lo" },
    content: "• Bệnh nhân đi làm về, leo 3 tầng cầu thang thì thấy tức ngực và hơi khó thở; ngồi nghỉ khoảng 5 phút thì đỡ.\n" \
             "• Bệnh nhân ho khan nhiều khi nằm vào ban đêm, ngủ không ngon.\n" \
             "• Bệnh nhân hơi lo vì mẹ bị bệnh tim." },
  { days: 2, time: "07:30", patient: "patient1@example.com", summary: :ready, locale: "en",
    answers: { main_symptom: "Sore throat and a dry cough", symptom_start: "1_3_days", severity: 3,
               current_medicines: "Honey and warm water", allergies: "" },
    content: "" },
  # The English summary with AI points (the README's doctor screenshot). Written by hand like the others, in the
  # format the job saves: third person, only what the patient said, no diagnosis (BR-053).
  { days: 2, time: "08:00", patient: "patient2@example.com", summary: :ready, locale: "en",
    answers: { main_symptom: "Itchy rash on both arms", symptom_start: "1_4_weeks", severity: 4,
               current_medicines: "Antihistamine cream from the pharmacy", allergies: "None known",
               other_notes: "It started about a week after I changed my washing powder. It itches more at night and " \
                            "wakes me up. The cream from the pharmacy has not helped much." },
    content: "• The patient says the rash started about a week after they changed their washing powder.\n" \
             "• The patient says it itches more at night and wakes them up.\n" \
             "• The patient says the cream from the pharmacy has not helped much." },
  { days: 3, time: "08:30", patient: "patient2@example.com", summary: :failed, error_code: "rate_limited", locale: "vi",
    answers: { main_symptom: "Đau đầu vào buổi chiều", symptom_start: "today", severity: 6,
               other_notes: "Tôi làm việc với máy tính cả ngày, chiều nào cũng đau đầu, nghỉ một lúc thì đỡ." } },
  { days: 3, time: "07:30", patient: "patient1@example.com", summary: nil } # booked, no form yet
].freeze

ActiveRecord::Base.transaction do
  lan = User.find_by!(email_address: "doctor1@example.com")

  DEMO_APPOINTMENTS.each do |demo|
    hour, min = demo[:time].split(":").map(&:to_i)
    starts_at = (Time.zone.today + demo[:days]).in_time_zone.change(hour: hour, min: min)
    slot = AvailabilitySlot.active.find_or_create_by!(doctor: lan, starts_at: starts_at)
    next if slot.booked_appointment # already seeded, or booked by hand in development: leave it as it is

    appointment = Appointment.create!(availability_slot: slot, patient: User.find_by!(email_address: demo[:patient]))
    next unless demo[:summary]

    form = IntakeForm.create!(appointment: appointment, locale: demo[:locale], **demo[:answers])
    case demo[:summary]
    when :ready then VisitSummary.create!(intake_form: form, status: "ready", content: demo[:content])
    # Failed after all 4 calls, so the page offers "Try again" (BR-052). Never pending: in production the seeds run
    # at every boot, and VisitSummary.requeue_stale! would send a stale pending one to Gemini by itself.
    when :failed then VisitSummary.create!(intake_form: form, status: "failed", error_code: demo[:error_code], llm_calls: 4)
    end
  end
end

puts "Seeds: #{User.doctor.count} doctors (#{DoctorProfile.count} profiles), #{User.patient.count} patients, " \
     "#{VisitSummary.count} AI summaries, in #{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - seeds_started).round(2)} s."
