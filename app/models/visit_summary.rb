# The AI pre-visit summary of one intake form (data-model.md, BR-050 to BR-057). Created `pending` with the form, in
# the same transaction; SummarizeIntakeFormJob makes it `ready` or `failed`. The doctor reads it (v0.2 PR 3); the
# patient never does (BR-005).
class VisitSummary < ApplicationRecord
  # BR-052, visit_summaries_error_code_check. The doctor's page translates them.
  ERROR_CODES = %w[rate_limited timeout unavailable not_configured rejected empty_response unexpected].freeze

  belongs_to :intake_form

  # BR-051. Stored as strings, checked by visit_summaries_status_check (ADR-0003).
  enum :status, { pending: "pending", ready: "ready", failed: "failed" }, validate: true
end
