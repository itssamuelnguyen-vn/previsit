# visit_summaries: docs/architecture/data-model.md, BR-050 to BR-057. One summary per form (the form is sent once,
# ADR-0002 Deferred).
class CreateVisitSummaries < ActiveRecord::Migration[8.1]
  def change
    create_table :visit_summaries do |t|
      # BR-057: one summary per form, enforced here; a job that runs twice cannot make a second one.
      t.references :intake_form, null: false, foreign_key: true, index: { unique: true }
      t.string :status, null: false, default: "pending" # BR-051, ADR-0003
      t.text :content                                    # set when ready, in the form's locale (BR-073)
      t.string :error_code                               # set when failed (BR-052); the doctor's page translates it

      t.timestamps
    end

    add_check_constraint :visit_summaries, "status IN ('pending', 'ready', 'failed')", name: "visit_summaries_status_check"
    add_check_constraint :visit_summaries,
                         "error_code IN ('rate_limited', 'timeout', 'unavailable', 'not_configured', 'rejected', " \
                         "'empty_response', 'unexpected')",
                         name: "visit_summaries_error_code_check"
    # Each state has exactly its own data, like appointments_cancelled_at_check.
    add_check_constraint :visit_summaries, "(status = 'ready') = (content IS NOT NULL)",
                         name: "visit_summaries_content_check"
    add_check_constraint :visit_summaries, "(status = 'failed') = (error_code IS NOT NULL)",
                         name: "visit_summaries_error_code_presence_check"
  end
end
