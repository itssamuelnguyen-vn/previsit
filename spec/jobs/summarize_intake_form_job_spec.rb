require "rails_helper"

# data-model.md "Summary job"; BR-050 to BR-057. No spec calls the LLM: VisitSummaryWriter (or RubyLLM.chat under it)
# is stubbed. The test adapter performs the job's own retries at once inside perform_enqueued_jobs.
RSpec.describe SummarizeIntakeFormJob, type: :job do
  include ActiveJob::TestHelper

  let(:form) { create(:intake_form, locale: "vi", main_symptom: "Ho khan về đêm", other_notes: "  dem nam ho nhieu  ") }
  let(:summary) { create(:visit_summary, intake_form: form) }
  let(:writer) { instance_double(VisitSummaryWriter) }

  before { allow(VisitSummaryWriter).to receive(:new).and_return(writer) }

  def run_job = perform_enqueued_jobs { described_class.perform_later(summary.id) }
  def retryable(code) = VisitSummaryWriter::RetryableError.new(code)
  def written(text, output_tokens = 42) = VisitSummaryWriter::Result.new(text: text, output_tokens: output_tokens)

  it "makes the summary ready, calling the writer once with only the story and the form's locale (BR-055, BR-073)",
     :aggregate_failures do
    allow(writer).to receive(:call).and_return(written("• Ho nhiều về đêm."))
    run_job

    expect(writer).to have_received(:call).once.with(story: "dem nam ho nhieu", locale: "vi")
    expect(summary.reload).to have_attributes(status: "ready", content: "• Ho nhiều về đêm.", error_code: nil)
  end

  # BR-053 (owner's choice, 2026-12-11): the digest line is made by code, the AI only reads the patient's story.
  describe "BR-053: a form with no story" do
    it "is ready at once with no AI text, and Gemini is never called", :aggregate_failures do
      form.update_columns(answers: form.answers.merge("other_notes" => nil))
      run_job

      expect(VisitSummaryWriter).not_to have_received(:new)
      expect(summary.reload).to have_attributes(status: "ready", content: "", error_code: nil)
    end

    it "treats a story of spaces and new lines as no story" do
      form.update_columns(answers: form.answers.merge("other_notes" => " \n  "))
      run_job

      expect(VisitSummaryWriter).not_to have_received(:new)
    end
  end

  it "logs the output token count at info level: a number, never the summary (BR-061)", :aggregate_failures do
    allow(writer).to receive(:call).and_return(written("Ho khan về đêm.", 57))
    logged = []
    allow(described_class.logger).to receive(:info).and_call_original
    allow(described_class.logger).to receive(:info).with(a_string_including("ready")) { |message| logged << message }
    run_job

    expect(logged).to eq([ "SummarizeIntakeFormJob: summary #{summary.id} ready, 57 output tokens" ])
  end

  describe "BR-057: idempotent" do
    it "does not call the LLM for a summary that is not pending", :aggregate_failures do
      allow(writer).to receive(:call)
      [ create(:visit_summary, :ready), create(:visit_summary, :failed) ].each do |done|
        perform_enqueued_jobs { described_class.perform_later(done.id) }
      end

      expect(writer).not_to have_received(:call)
    end

    it "calls the LLM once when the same job runs twice" do
      allow(writer).to receive(:call).and_return(written("Summary"))
      2.times { described_class.perform_now(summary.id) }

      expect(writer).to have_received(:call).once
    end

    # Two runs both saw `pending` before their slow LLM call; the second must not overwrite the first (ADR-0002, 7).
    it "throws away its result when the summary changed during the LLM call" do
      allow(writer).to receive(:call) do
        VisitSummary.where(id: summary.id).update_all(status: "ready", content: "First run", updated_at: Time.current)
        written("Second run")
      end
      run_job

      expect(summary.reload.content).to eq("First run")
    end

    it "does nothing for a summary that no longer exists" do
      allow(writer).to receive(:call)

      expect { described_class.perform_now(0) }.not_to raise_error
    end
  end

  describe "BR-052: retries" do
    it "tries again after a rate limit and ends ready when a retry works", :aggregate_failures do
      calls = 0
      allow(writer).to receive(:call) { (calls += 1) < 4 ? raise(retryable("rate_limited")) : written("Summary") }
      run_job

      expect(calls).to eq(4)
      expect(summary.reload).to be_ready
    end

    it "calls the LLM exactly 4 times (1 + 3 retries), then fails with the last error code", :aggregate_failures do
      allow(writer).to receive(:call).and_raise(retryable("rate_limited"))
      run_job

      expect(writer).to have_received(:call).exactly(4).times
      expect(summary.reload).to have_attributes(status: "failed", error_code: "rate_limited", llm_calls: 4)
    end

    it "waits about 3, 18, then 83 seconds between the calls" do
      expect((1..3).map { described_class.wait_after(it) }).to eq([ 3.seconds, 18.seconds, 83.seconds ])
    end

    # Key Value Free keeps no data across a restart: a retry waiting in Redis is lost, and the job is enqueued again
    # with Active Job's own count back at 1. The count in the database still stops it at 4 calls in all.
    it "makes at most 4 calls in all when its waiting retries are lost again and again", :aggregate_failures do
      allow(writer).to receive(:call).and_raise(retryable("rate_limited"))
      10.times do
        described_class.perform_now(summary.id)
        clear_enqueued_jobs # the retry it enqueued is lost
      end

      expect(writer).to have_received(:call).exactly(4).times
      expect(summary.reload).to have_attributes(status: "failed", error_code: "rate_limited", llm_calls: 4)
    end

    # The owner's rule (2026-12-11): enqueued again at every boot, a summary still costs at most 4 calls in all.
    it "makes at most 4 calls in all when it is enqueued again at boot again and again", :aggregate_failures do
      allow(writer).to receive(:call).and_raise(retryable("rate_limited"))
      summary
      10.times do
        travel 11.minutes
        VisitSummary.requeue_stale!
        enqueued_jobs.map { it["arguments"] }.each { described_class.perform_now(*it) }
        clear_enqueued_jobs # the retries it enqueued are lost with Redis
      end

      expect(writer).to have_received(:call).exactly(4).times
      expect(summary.reload).to have_attributes(status: "failed", error_code: "rate_limited", llm_calls: 4)
    end

    # The process stopped during the 4th call (a deploy, the free web service going to sleep): nothing is left to try.
    it "fails with unavailable, with no call, a pending summary whose 4 calls are used up", :aggregate_failures do
      summary.update_column(:llm_calls, 4)
      allow(writer).to receive(:call)
      run_job

      expect(writer).not_to have_received(:call)
      expect(summary.reload).to have_attributes(status: "failed", error_code: "unavailable")
    end

    # Through the real service: ruby_llm's ConnectionError, whose cause is a Faraday timeout, is retried.
    it "retries a ruby_llm timeout (ConnectionError#timeout?) 4 times, then fails with timeout", :aggregate_failures do
      allow(VisitSummaryWriter).to receive(:new).and_call_original
      chat = instance_double(RubyLLM::Chat)
      allow(RubyLLM).to receive(:chat).and_return(chat)
      %i[with_instructions with_temperature with_max_output_tokens with_thinking].each { allow(chat).to receive(it).and_return(chat) }
      allow(chat).to receive(:ask) do
        raise Faraday::TimeoutError, "timed out"
      rescue Faraday::TimeoutError
        raise RubyLLM::ConnectionError, "timed out"
      end
      run_job

      expect(chat).to have_received(:ask).exactly(4).times
      expect(summary.reload).to have_attributes(status: "failed", error_code: "timeout")
    end

    # Production reads GEMINI_API_KEY and does not stop at boot without it (the nightly reset runs rake with no key).
    # Through the real service and ruby_llm: no key is a ConfigurationError, a permanent error, so no retry.
    it "fails at once with not_configured when there is no Gemini key", :aggregate_failures do
      allow(VisitSummaryWriter).to receive(:new).and_call_original
      allow(RubyLLM.config).to receive(:gemini_api_key).and_return(nil)
      run_job

      expect(VisitSummaryWriter).to have_received(:new).once
      expect(summary.reload).to have_attributes(status: "failed", error_code: "not_configured")
    end

    it "fails at once on a permanent error, with its code", :aggregate_failures do
      allow(writer).to receive(:call).and_raise(VisitSummaryWriter::PermanentError.new("empty_response"))
      run_job

      expect(writer).to have_received(:call).once
      expect(summary.reload).to have_attributes(status: "failed", error_code: "empty_response")
    end

    # b) The catch-all handler: the summary never stays pending, and Rails.error hears about the bug.
    it "fails with unexpected on any other error, and reports it", :aggregate_failures do
      allow(writer).to receive(:call).and_raise(NoMethodError, "boom")
      allow(Rails.error).to receive(:report)

      expect { run_job }.not_to raise_error
      expect(writer).to have_received(:call).once
      expect(summary.reload).to have_attributes(status: "failed", error_code: "unexpected")
      expect(Rails.error).to have_received(:report).with(an_instance_of(NoMethodError), hash_including(handled: true))
    end

    # Rails.error.report alone left the error invisible in development (nothing subscribes there): the owner's
    # real-key test failed with "unexpected" and no trace in any log.
    it "logs an unexpected error's class and message at error level, never the answers or a backtrace", :aggregate_failures do
      allow(writer).to receive(:call).and_raise(ArgumentError, "cannot disable thinking")
      logged = []
      allow(described_class.logger).to receive(:error) { |message| logged << message }
      run_job

      expect(logged.join).to include("summary #{summary.id} failed: unexpected (ArgumentError: cannot disable thinking)")
      expect(logged.join).not_to include("Ho khan")
      expect(logged.join).not_to include(".rb:")
    end

    it "logs the error code and the original error, never the patient's answers (BR-061)", :aggregate_failures do
      allow(writer).to receive(:call).and_raise(VisitSummaryWriter::PermanentError.new("rejected"))
      logged = []
      allow(described_class.logger).to receive(:warn) { |message| logged << message }
      run_job

      expect(logged.join).to include("rejected")
      expect(logged.join).not_to include("Ho khan")
    end

    it "leaves retrying to Active Job: Sidekiq adds no retries of its own" do
      expect(described_class.get_sidekiq_options["retry"]).to be(false)
    end
  end
end
