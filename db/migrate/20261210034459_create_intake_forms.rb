# intake_forms: docs/architecture/data-model.md, BR-040 to BR-045, BR-054, BR-073. The form is sent once and never
# edited (ADR-0002 Deferred), so there is no version column.
class CreateIntakeForms < ActiveRecord::Migration[8.1]
  def change
    create_table :intake_forms do |t|
      # BR-040: one form per appointment. The unique index also stops two sends at the same moment.
      t.references :appointment, null: false, foreign_key: true, index: { unique: true }
      t.jsonb :answers, null: false, default: {}        # BR-041, read with store_accessor
      t.string :locale, null: false                     # BR-073: en or vi, the language the summary is written in
      t.string :red_flags, array: true, null: false, default: [] # BR-054: codes, e.g. "chest_pain"

      t.timestamps # created_at = the time the form was sent, used for "late" (BR-042)
    end

    add_check_constraint :intake_forms, "locale IN ('en', 'vi')", name: "intake_forms_locale_check"

    # BR-041: the required fields have a value. COALESCE matters: a missing key gives NULL, and a CHECK passes on NULL.
    add_check_constraint :intake_forms,
                         "COALESCE(answers ->> 'main_symptom', '') <> '' " \
                         "AND COALESCE(answers ->> 'symptom_start', '') <> '' " \
                         "AND COALESCE(answers ->> 'severity', '') <> ''",
                         name: "intake_forms_answers_required_check"

    # BR-041: "when it started" is one value of a fixed list (a missing key is caught by the check above).
    add_check_constraint :intake_forms,
                         "answers ->> 'symptom_start' IN ('today', '1_3_days', '4_7_days', '1_4_weeks', 'over_1_month')",
                         name: "intake_forms_symptom_start_check"

    add_check_constraint :intake_forms,
                         "red_flags <@ ARRAY['chest_pain', 'trouble_breathing', 'fainting', 'heavy_bleeding']::varchar[]",
                         name: "intake_forms_red_flags_check"
  end
end
