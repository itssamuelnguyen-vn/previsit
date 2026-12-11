# Writes the AI pre-visit summary of one intake form (data-model.md, "Summary job"; BR-050 to BR-057).
# The only argument is the summary id (ADR-0002, point 4).
class SummarizeIntakeFormJob < ApplicationJob
  # BR-052: the first call and up to 3 retries. VisitSummaryWriter turns ruby_llm's own retries off, so this is
  # also the most calls one summary can cost.
  ATTEMPTS = 4

  # ADR-0002, point 4: enqueued inside IntakeForm.submit's transaction, the job is sent to the queue only after the
  # commit, and dropped on a rollback. Set here on purpose rather than left to the Rails default.
  self.enqueue_after_transaction_commit = true

  # Active Job does the retrying (retry_on below). Sidekiq must not add its own 25 retries on top.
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

  # Waits about 3 s, 18 s, then 83 s (Active Job's :polynomially_longer), so all 4 calls end well within
  # VisitSummary::STALE_AFTER. The block runs once the attempts are used up; it is called on the class, so it gets
  # the job.
  retry_on VisitSummaryWriter::RetryableError, attempts: ATTEMPTS, wait: :polynomially_longer do |job, error|
    job.log_failure(error)
    job.fail_summary(error.code)
  end

  def perform(visit_summary_id)
    summary = VisitSummary.includes(:intake_form).find_by(id: visit_summary_id)
    # BR-057: already done (the same job ran twice), or gone. No LLM call.
    return logger.info("SummarizeIntakeFormJob: summary #{visit_summary_id} is not pending, skipped") unless summary&.pending?

    form = summary.intake_form
    # BR-053 (owner's choice, 2026-12-11): the AI only turns the patient's own words into points; the digest line is
    # made by code. No story: nothing for the AI to do, so the summary is ready with no AI text, and Gemini is never
    # called. "" and not nil: visit_summaries_content_check wants content on every ready summary.
    return finish_without_ai(summary) if form.story.empty?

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
