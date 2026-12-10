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
