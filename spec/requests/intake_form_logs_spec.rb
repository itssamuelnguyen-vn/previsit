require "rails_helper"

# BR-061, and the privacy page's promise: what a patient writes in the intake form never reaches the logs. Production
# logs at info, where Rails writes each request's "Parameters:" line. This reads that line itself, through the real
# request, at info level, instead of only asking the filter (spec/initializers/filter_parameter_logging_spec.rb).
RSpec.describe "Intake form answers in the log", type: :request do
  let(:patient) { create(:user, password: "fixture-pass-123") }
  let(:appointment) do
    create(:appointment, patient: patient, availability_slot: create(:availability_slot, starts_at: 2.days.from_now.change(hour: 9)))
  end
  let(:answers) do
    { main_symptom: "Cough-marker-1", symptom_start: "4_7_days", severity: "4", current_medicines: "Medicine-marker-2",
      allergies: "Allergy-marker-3", other_notes: "Story-marker-4" }
  end

  def log_of
    output = StringIO.new
    original = ActionController::Base.logger
    ActionController::Base.logger = ActiveSupport::Logger.new(output, level: :info)
    yield
    output.string
  ensure
    ActionController::Base.logger = original
  end

  before { post session_path, params: { email_address: patient.email_address, password: "fixture-pass-123" } }

  it "BR-061: writes the Parameters line with every answer filtered", :aggregate_failures do
    log = log_of { post appointment_intake_form_path(appointment), params: { intake_form: answers } }

    expect(IntakeForm.find_by(appointment: appointment)).to be_present # the form was really sent
    expect(log).to include("Parameters:")
    %w[Cough-marker-1 Medicine-marker-2 Allergy-marker-3 Story-marker-4].each { expect(log).not_to include(it) }
  end

  it "BR-061: filters the answers by their own names too, if they ever arrive outside the intake_form scope" do
    log = log_of { post appointment_intake_form_path(appointment), params: answers }

    %w[Cough-marker-1 Medicine-marker-2 Allergy-marker-3 Story-marker-4].each { expect(log).not_to include(it) }
  end
end
