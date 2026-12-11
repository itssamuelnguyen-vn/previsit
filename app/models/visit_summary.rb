# The AI pre-visit summary of one intake form (data-model.md, BR-050 to BR-057). Created `pending` with the form, in
# the same transaction; SummarizeIntakeFormJob makes it `ready` or `failed`. The doctor reads it (v0.2 PR 3); the
# patient never does (BR-005).
class VisitSummary < ApplicationRecord
  # BR-052, visit_summaries_error_code_check. The doctor's page translates them.
  ERROR_CODES = %w[rate_limited timeout unavailable not_configured rejected empty_response unexpected].freeze
  # BR-052: a summary still pending after this long has probably lost its job (Redis down at enqueue, a killed
  # worker). The job's own 4 calls with their waits end well within it.
  STALE_AFTER = 10.minutes
  # BR-052: the first call and up to 3 retries, counted in llm_calls (visit_summaries_llm_calls_check). The count is
  # in the database, not in the job: a retry waiting in Redis can be lost (ADR-0008), and the job enqueued again
  # must not get 4 more calls.
  MAX_LLM_CALLS = 4

  belongs_to :intake_form

  # BR-051. Stored as strings, checked by visit_summaries_status_check (ADR-0003).
  enum :status, { pending: "pending", ready: "ready", failed: "failed" }, validate: true

  # ADR-0002, point 7: every status change is a conditional update on the status we expect, so two job runs (or two
  # Retry clicks) cannot both win. Each returns true when this call made the change, false when someone else did.
  # update_all skips callbacks and Rails' timestamps, so updated_at is set by hand: the stale rule below reads it.
  def finish!(content)
    change_status(from: self.class.where(status: :pending), status: :ready, content: content)
  end

  def fail!(code)
    change_status(from: self.class.where(status: :pending), status: :failed, error_code: code)
  end

  # BR-052: the doctor's Retry, for a failed summary, or a pending one that has waited more than STALE_AFTER.
  # Same summary, no new row; the job is enqueued again only when this call made the change.
  # The doctor chose to spend more calls: the count starts again from 0, a new round of at most MAX_LLM_CALLS.
  def retry!
    retriable = self.class.where(status: :failed).or(self.class.where(status: :pending, updated_at: ...STALE_AFTER.ago))
    return false unless change_status(from: retriable, status: :pending, error_code: nil, llm_calls: 0)

    SummarizeIntakeFormJob.perform_later(id)
    true
  end

  # BR-052: takes one of the MAX_LLM_CALLS before the job calls the LLM. One conditional update, so two runs of the
  # job cannot both take the last call. False when none is left or the summary is no longer pending. Also restarts
  # the stale clock: a summary whose job is still calling is not stuck.
  def count_llm_call!
    self.class.where(id: id, status: :pending, llm_calls: ...MAX_LLM_CALLS)
        .update_all([ "llm_calls = llm_calls + 1, updated_at = ?", Time.current ]) == 1
  end

  # For the doctor's page (v0.2 PR 3): whether Retry is offered. retry! checks again in the database.
  def retriable?
    failed? || (pending? && updated_at < STALE_AFTER.ago)
  end

  private

  def change_status(from:, **changes)
    from.where(id: id).update_all(**changes, updated_at: Time.current) == 1
  end
end
