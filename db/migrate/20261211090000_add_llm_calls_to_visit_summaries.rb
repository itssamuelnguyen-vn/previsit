# BR-052: the LLM calls of a summary are counted in the database. The job's own count (Active Job's executions)
# lives in Redis with the waiting retry, and Key Value Free keeps no data across a restart: a job enqueued again
# would start from 1 and could call the LLM more than 4 times (ADR-0008).
class AddLlmCallsToVisitSummaries < ActiveRecord::Migration[8.1]
  def change
    # Existing rows start at 0: a summary that is ready or failed is never called again, and a pending one gets its
    # 4 calls, as before.
    add_column :visit_summaries, :llm_calls, :integer, null: false, default: 0
    add_check_constraint :visit_summaries, "llm_calls BETWEEN 0 AND 4", name: "visit_summaries_llm_calls_check"
  end
end
