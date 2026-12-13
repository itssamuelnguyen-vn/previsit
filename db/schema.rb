# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_13_015537) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "appointments", force: :cascade do |t|
    t.bigint "availability_slot_id", null: false
    t.bigint "patient_id", null: false
    t.string "status", default: "booked", null: false
    t.datetime "cancelled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["availability_slot_id"], name: "index_appointments_on_availability_slot_id"
    t.index ["availability_slot_id"], name: "index_appointments_on_slot_when_booked", unique: true, where: "((status)::text = 'booked'::text)"
    t.index ["patient_id"], name: "index_appointments_on_patient_id"
    t.check_constraint "(status::text = 'cancelled'::text) = (cancelled_at IS NOT NULL)", name: "appointments_cancelled_at_check"
    t.check_constraint "status::text = ANY (ARRAY['booked'::character varying, 'cancelled'::character varying]::text[])", name: "appointments_status_check"
  end

  create_table "availability_slots", force: :cascade do |t|
    t.bigint "doctor_id", null: false
    t.datetime "starts_at", null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["doctor_id", "starts_at"], name: "index_availability_slots_on_doctor_id_and_starts_at_active", unique: true, where: "(deleted_at IS NULL)"
    t.index ["doctor_id"], name: "index_availability_slots_on_doctor_id"
    t.check_constraint "(EXTRACT(minute FROM starts_at) = ANY (ARRAY[0::numeric, 30::numeric])) AND EXTRACT(second FROM starts_at) = 0::numeric", name: "availability_slots_starts_at_check"
  end

  create_table "doctor_profiles", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "display_name", null: false
    t.string "specialty", null: false
    t.text "bio"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_doctor_profiles_on_user_id", unique: true
    t.check_constraint "specialty::text = ANY (ARRAY['general_practice'::character varying, 'pediatrics'::character varying, 'dermatology'::character varying]::text[])", name: "doctor_profiles_specialty_check"
  end

  create_table "intake_forms", force: :cascade do |t|
    t.bigint "appointment_id", null: false
    t.jsonb "answers", default: {}, null: false
    t.string "locale", null: false
    t.string "red_flags", default: [], null: false, array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["appointment_id"], name: "index_intake_forms_on_appointment_id", unique: true
    t.check_constraint "(answers ->> 'symptom_start'::text) = ANY (ARRAY['today'::text, '1_3_days'::text, '4_7_days'::text, '1_4_weeks'::text, 'over_1_month'::text])", name: "intake_forms_symptom_start_check"
    t.check_constraint "COALESCE(answers ->> 'main_symptom'::text, ''::text) <> ''::text AND COALESCE(answers ->> 'symptom_start'::text, ''::text) <> ''::text AND COALESCE(answers ->> 'severity'::text, ''::text) <> ''::text", name: "intake_forms_answers_required_check"
    t.check_constraint "locale::text = ANY (ARRAY['en'::character varying, 'vi'::character varying]::text[])", name: "intake_forms_locale_check"
    t.check_constraint "red_flags <@ ARRAY['chest_pain'::character varying, 'trouble_breathing'::character varying, 'fainting'::character varying, 'heavy_bleeding'::character varying]", name: "intake_forms_red_flags_check"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "role", default: "patient", null: false
    t.datetime "confirmed_at"
    t.string "display_name"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
    t.check_constraint "display_name IS NULL OR char_length(display_name::text) >= 1 AND char_length(display_name::text) <= 40", name: "users_display_name_check"
    t.check_constraint "role::text = ANY (ARRAY['patient'::character varying, 'doctor'::character varying]::text[])", name: "users_role_check"
  end

  create_table "visit_summaries", force: :cascade do |t|
    t.bigint "intake_form_id", null: false
    t.string "status", default: "pending", null: false
    t.text "content"
    t.string "error_code"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "llm_calls", default: 0, null: false
    t.index ["intake_form_id"], name: "index_visit_summaries_on_intake_form_id", unique: true
    t.check_constraint "(status::text = 'failed'::text) = (error_code IS NOT NULL)", name: "visit_summaries_error_code_presence_check"
    t.check_constraint "(status::text = 'ready'::text) = (content IS NOT NULL)", name: "visit_summaries_content_check"
    t.check_constraint "error_code::text = ANY (ARRAY['rate_limited'::character varying, 'timeout'::character varying, 'unavailable'::character varying, 'not_configured'::character varying, 'rejected'::character varying, 'empty_response'::character varying, 'unexpected'::character varying]::text[])", name: "visit_summaries_error_code_check"
    t.check_constraint "llm_calls >= 0 AND llm_calls <= 4", name: "visit_summaries_llm_calls_check"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'ready'::character varying, 'failed'::character varying]::text[])", name: "visit_summaries_status_check"
  end

  add_foreign_key "appointments", "availability_slots"
  add_foreign_key "appointments", "users", column: "patient_id"
  add_foreign_key "availability_slots", "users", column: "doctor_id"
  add_foreign_key "doctor_profiles", "users"
  add_foreign_key "intake_forms", "appointments"
  add_foreign_key "sessions", "users"
  add_foreign_key "visit_summaries", "intake_forms"
end
