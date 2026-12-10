# doctor_profiles.specialty becomes a code (general_practice, pediatrics, dermatology) shown through the locale
# files, like users.role (ADR-0003). Existing rows hold the English names the seeds used; they are changed to codes
# first, so the check constraint can be added. Any other value makes the migration fail on purpose: it needs a look.
class AddSpecialtyCheckToDoctorProfiles < ActiveRecord::Migration[8.1]
  CODES = { "General practice" => "general_practice", "Pediatrics" => "pediatrics", "Dermatology" => "dermatology" }.freeze

  def up
    CODES.each do |name, code|
      execute "UPDATE doctor_profiles SET specialty = #{quote(code)} WHERE specialty = #{quote(name)}"
    end
    add_check_constraint :doctor_profiles, "specialty IN ('general_practice', 'pediatrics', 'dermatology')",
                         name: "doctor_profiles_specialty_check"
  end

  def down
    remove_check_constraint :doctor_profiles, name: "doctor_profiles_specialty_check"
    CODES.each do |name, code|
      execute "UPDATE doctor_profiles SET specialty = #{quote(name)} WHERE specialty = #{quote(code)}"
    end
  end
end
