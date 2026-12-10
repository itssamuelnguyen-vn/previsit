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
end
