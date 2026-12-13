# Writes the AI pre-visit summary of one intake form (data-model.md, "Summary job"; BR-050 to BR-057).
# The only argument is the summary id (ADR-0002, point 4).
class SummarizeIntakeFormJob < ApplicationJob
  # ADR-0002, point 4: enqueued inside IntakeForm.submit's transaction, the job is sent to the queue only after the
  # commit, and dropped on a rollback. Set here on purpose rather than left to the Rails default.
  self.enqueue_after_transaction_commit = true

  # Active Job does the retrying (retry_job below). Sidekiq must not add its own 25 retries on top.
  sidekiq_options retry: false

  # ORDER MATTERS. rescue_from, retry_on and discard_on all add handlers, and Rails looks for one from the LAST
  # declared to the first. So the catch-all StandardError goes FIRST: it only runs for an error no handler below
  # knows. Declared last, it would catch everything, and the retries would never happen.
  rescue_from StandardError do |error|
    # A bug, not the LLM: report it (Rails.error reaches any error tracker), and never leave the summary pending.
    Rails.error.report(error, handled: true, context: { visit_summary_id: arguments.first })
    # Also the log: nothing subscribes to Rails.error in development, so without this line the error is invisible.
    # Class and message only: no backtrace, never the answers (BR-061).
    logger.error("SummarizeIntakeFormJob: summary #{arguments.first} failed: unexpected (#{error.class}: #{error.message})")
    fail_summary("unexpected")
  end

  rescue_from VisitSummaryWriter::PermanentError do |error|
    log_failure(error)
    fail_summary(error.code)
  end

  # BR-052: try again while the summary has calls left, counted in the database (VisitSummary#count_llm_call!), not
  # with retry_on's attempts: those are counted in the job, which lives in Redis and starts again from 1 when it is
  # enqueued again after a lost retry (ADR-0008). VisitSummaryWriter turns ruby_llm's own retries off, so
  # MAX_LLM_CALLS is also the most calls one summary can cost.
  rescue_from VisitSummaryWriter::RetryableError do |error|
    summary = VisitSummary.find_by(id: arguments.first)
    if summary&.pending? && summary.llm_calls < VisitSummary::MAX_LLM_CALLS
      retry_job(wait: self.class.wait_after(summary.llm_calls))
    else
      log_failure(error)
      fail_summary(error.code)
    end
  end

  # About 3 s, 18 s, then 83 s after the 1st, 2nd and 3rd call (calls**4 + 2, Active Job's :polynomially_longer
  # without the random part), so all 4 calls end well within VisitSummary::STALE_AFTER.
  def self.wait_after(calls) = ((calls**4) + 2).seconds

  def perform(visit_summary_id)
    summary = VisitSummary.includes(:intake_form).find_by(id: visit_summary_id)
    # BR-057: already done (the same job ran twice), or gone. No LLM call.
    return logger.info("SummarizeIntakeFormJob: summary #{visit_summary_id} is not pending, skipped") unless summary&.pending?

    form = summary.intake_form
    # BR-053 (owner's choice, 2026-12-11): the AI only turns the patient's own words into points; the digest line is
    # made by code. No story: nothing for the AI to do, so the summary is ready with no AI text, and Gemini is never
    # called. "" and not nil: visit_summaries_content_check wants content on every ready summary.
    return finish_without_ai(summary) if form.story.empty?
    return out_of_calls(summary) unless summary.count_llm_call!

    result = VisitSummaryWriter.new.call(story: form.story, locale: form.locale)
    if summary.finish!(result.text)
      # The token count only: a number, never the summary (BR-061).
      logger.info("SummarizeIntakeFormJob: summary #{summary.id} ready, #{result.output_tokens || 'unknown'} output tokens")
    else
      # 0 rows changed: another run finished first. Its result stays; this one is thrown away (BR-057).
      logger.info("SummarizeIntakeFormJob: summary #{summary.id} changed meanwhile, result discarded")
    end
  end

  def finish_without_ai(summary)
    return unless summary.finish!("")

    logger.info("SummarizeIntakeFormJob: summary #{summary.id} ready, no story so no LLM call")
  end

  # BR-052: no call left. Either another run finished the summary meanwhile, or every call was made by runs that
  # were lost before they could record an answer (the process stopped during a call). Then nothing is left to try:
  # failed, and the doctor can press Retry, which starts a new round.
  def out_of_calls(summary)
    return logger.info("SummarizeIntakeFormJob: summary #{summary.id} is not pending, skipped") unless summary.reload.pending?

    logger.warn("SummarizeIntakeFormJob: summary #{summary.id} failed: unavailable (all #{VisitSummary::MAX_LLM_CALLS} LLM calls used)")
    summary.fail!("unavailable")
  end

  # The code, and the original ruby_llm error (its message is redacted: config/initializers/ruby_llm.rb). Never the
  # answers or the summary (BR-061).
  def log_failure(error)
    original = error.cause ? " (#{error.cause.class}: #{error.cause.message})" : ""
    logger.warn("SummarizeIntakeFormJob: summary #{arguments.first} failed: #{error.code}#{original}")
  end

  def fail_summary(code)
    VisitSummary.find_by(id: arguments.first)&.fail!(code)
  end
end
