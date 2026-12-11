require "rails_helper"

# Database rules of visit_summaries (data-model.md, BR-050 to BR-057). Database examples skip Ruby validations on
# purpose (update_columns, save!(validate: false)), so they prove PostgreSQL itself rejects the row.
RSpec.describe VisitSummary, type: :model do
  let(:summary) { create(:visit_summary) }

  it "BR-057: allows one summary per form (index_visit_summaries_on_intake_form_id)" do
    expect { build(:visit_summary, intake_form: summary.intake_form).save!(validate: false) }
      .to raise_error(ActiveRecord::RecordNotUnique, /index_visit_summaries_on_intake_form_id/)
  end

  it "BR-051: rejects a status other than pending, ready or failed (visit_summaries_status_check)" do
    expect { summary.update_column(:status, "skipped") }
      .to raise_error(ActiveRecord::CheckViolation, /visit_summaries_status_check/)
  end

  it "BR-052: rejects an unknown error code (visit_summaries_error_code_check)" do
    expect { summary.update_columns(status: "failed", error_code: "oops") }
      .to raise_error(ActiveRecord::CheckViolation, /visit_summaries_error_code_check/)
  end

  # ADR-0002, point 7: every status change is a conditional update. update_all skips Rails' timestamps, so
  # updated_at is set by hand (the stale-pending rule below reads it).
  describe "status changes" do
    before { travel_to Time.zone.local(2026, 12, 8, 10, 0) }

    it "finish! makes a pending summary ready, once", :aggregate_failures do
      travel 1.minute
      expect(summary.finish!("Summary")).to be(true)
      expect(summary.reload).to have_attributes(status: "ready", content: "Summary", updated_at: Time.current)
      expect(summary.finish!("Another")).to be(false)
      expect(summary.reload.content).to eq("Summary")
    end

    it "fail! makes a pending summary failed with a code, once", :aggregate_failures do
      travel 1.minute
      expect(summary.fail!("timeout")).to be(true)
      expect(summary.reload).to have_attributes(status: "failed", error_code: "timeout", updated_at: Time.current)
      expect(summary.fail!("rejected")).to be(false)
    end
  end

  # BR-052: the doctor's Retry (the button comes with the doctor's page). Also for a summary stuck pending: its job
  # may never have run (Redis down when it was enqueued, a killed worker).
  describe "#retry!" do
    include ActiveJob::TestHelper

    before { travel_to Time.zone.local(2026, 12, 8, 10, 0) }

    it "sets a failed summary back to pending, clears its code and enqueues the job again", :aggregate_failures do
      failed = create(:visit_summary, :failed)
      travel 1.minute

      expect(failed.retry!).to be(true)
      expect(failed.reload).to have_attributes(status: "pending", error_code: nil, updated_at: Time.current)
      expect(SummarizeIntakeFormJob).to have_been_enqueued.with(failed.id)
    end

    it "enqueues again a summary pending for more than 10 minutes, and restarts its clock", :aggregate_failures do
      stuck = create(:visit_summary)
      travel 11.minutes

      expect(stuck.retry!).to be(true)
      expect(stuck.reload.updated_at).to eq(Time.current)
      expect(SummarizeIntakeFormJob).to have_been_enqueued.with(stuck.id)
    end

    it "leaves alone a summary pending for 10 minutes or less: its job may still be running", :aggregate_failures do
      fresh = create(:visit_summary)
      travel 10.minutes

      expect(fresh.retry!).to be(false)
      expect(SummarizeIntakeFormJob).not_to have_been_enqueued
    end

    it "leaves alone a ready summary" do
      expect(create(:visit_summary, :ready).retry!).to be(false)
    end

    # A doctor's Retry starts a new round of at most 4 calls (BR-052): the doctor chose to spend them.
    it "starts the count of LLM calls again from 0" do
      failed = create(:visit_summary, :failed, llm_calls: 4)
      failed.retry!

      expect(failed.reload.llm_calls).to eq(0)
    end

    it "enqueues once when Retry is pressed twice" do
      failed = create(:visit_summary, :failed)
      2.times { VisitSummary.find(failed.id).retry! }

      expect(SummarizeIntakeFormJob).to have_been_enqueued.once
    end
  end

  # BR-052: the LLM calls of a summary are counted in the database, not in the job or in Redis, so a job enqueued again
  # after its retries were lost (Key Value Free keeps no data across a restart) cannot make more than 4 calls.
  describe "BR-052: at most 4 LLM calls, counted in the database" do
    it "rejects more than 4 calls (visit_summaries_llm_calls_check)" do
      expect { summary.update_column(:llm_calls, 5) }
        .to raise_error(ActiveRecord::CheckViolation, /visit_summaries_llm_calls_check/)
    end

    it "count_llm_call! adds one call and restarts the stale clock", :aggregate_failures do
      travel_to Time.zone.local(2026, 12, 8, 10, 0)
      summary
      travel 1.minute

      expect(summary.count_llm_call!).to be(true)
      expect(summary.reload).to have_attributes(llm_calls: 1, updated_at: Time.current)
    end

    it "count_llm_call! refuses a fifth call", :aggregate_failures do
      summary.update_column(:llm_calls, 4)

      expect(summary.count_llm_call!).to be(false)
      expect(summary.reload.llm_calls).to eq(4)
    end

    it "count_llm_call! refuses a summary that is no longer pending" do
      expect(create(:visit_summary, :failed).count_llm_call!).to be(false)
    end
  end

  # One violation per example: after an error PostgreSQL refuses every later statement in the same transaction.
  describe "each state has exactly its own data" do
    it "rejects a ready summary without content (visit_summaries_content_check)" do
      expect { summary.update_column(:status, "ready") }.to raise_error(ActiveRecord::CheckViolation, /visit_summaries_content_check/)
    end

    it "rejects content on a summary that is not ready (visit_summaries_content_check)" do
      expect { summary.update_column(:content, "text") }.to raise_error(ActiveRecord::CheckViolation, /visit_summaries_content_check/)
    end

    it "rejects a failed summary without an error code (visit_summaries_error_code_presence_check)" do
      expect { summary.update_column(:status, "failed") }
        .to raise_error(ActiveRecord::CheckViolation, /visit_summaries_error_code_presence_check/)
    end

    it "rejects an error code on a summary that is not failed (visit_summaries_error_code_presence_check)" do
      expect { summary.update_column(:error_code, "timeout") }
        .to raise_error(ActiveRecord::CheckViolation, /visit_summaries_error_code_presence_check/)
    end
  end
end
