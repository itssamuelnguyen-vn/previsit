# Writes the AI pre-visit summary of one intake form (data-model.md, "Summary job"; BR-050 to BR-057).
# The only argument is the summary id (ADR-0002, point 4).
class SummarizeIntakeFormJob < ApplicationJob
  # ADR-0002, point 4: enqueued inside IntakeForm.submit's transaction, the job is sent to the queue only after the
  # commit, and dropped on a rollback. Set here on purpose rather than left to the Rails default.
  self.enqueue_after_transaction_commit = true

  def perform(visit_summary_id)
    # The work comes with the LLM service class (next commit of this PR).
  end
end
