require "rails_helper"

# BR-061: what a patient writes about their health never reaches the logs. Rails filters request parameters (and
# ActiveRecord#inspect) with config.filter_parameters, matching parts of the key.
RSpec.describe "Filtered parameters" do
  let(:filter) { ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters) }

  it "BR-061: hides every answer of the intake form", :aggregate_failures do
    filtered = filter.filter("intake_form" => { "main_symptom" => "Dry cough", "other_notes" => "Since Monday" })

    expect(filtered["intake_form"]).to eq("[FILTERED]")
    expect(filter.filter("answers" => { "main_symptom" => "Dry cough" })["answers"]).to eq("[FILTERED]")
  end

  it "BR-061: hides the form's content when a form is inspected, for example in an error report" do
    form = build(:intake_form, main_symptom: "Dry cough at night")

    expect(form.inspect).not_to include("Dry cough")
  end

  # The AI summary restates the patient's words. The owner's real-key test found it in the SQL log of
  # VisitSummary#finish!: the column was not in the filter.
  it "BR-061: hides the AI summary when a summary is inspected" do
    summary = build(:visit_summary, :ready, content: "Dry cough at night")

    expect(summary.inspect).not_to include("Dry cough")
  end

  # /\Acontent\z/ matches the exact name: another key that merely contains "content" stays readable in the logs.
  it "hides a key named exactly content, and only that one", :aggregate_failures do
    expect(filter.filter("content" => "Dry cough")["content"]).to eq("[FILTERED]")
    expect(filter.filter("content_type" => "text/plain")["content_type"]).to eq("text/plain")
  end

  # Every column that holds health data. A new one must be added here, and to config.filter_parameters: Rails
  # filters SQL bind values, ActiveRecord#inspect and request params by name only.
  HEALTH_DATA_COLUMNS = {
    IntakeForm => %w[answers],   # the patient's answers (BR-041)
    VisitSummary => %w[content]  # the AI summary, which restates them (BR-053)
  }.freeze

  describe "BR-061: every column that holds health data is filtered" do
    HEALTH_DATA_COLUMNS.each do |model, columns|
      columns.each do |column|
        it "filters #{model.table_name}.#{column}", :aggregate_failures do
          expect(model.column_names).to include(column) # a renamed column must be renamed here too
          expect(ActiveSupport::ParameterFilter.new(ActiveRecord::Base.filter_attributes).filter(column => "x")[column])
            .to eq("[FILTERED]")
        end
      end
    end
  end
end
