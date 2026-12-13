# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  # BR-061: what a patient writes about their health. "intake_form" hides the whole form in a request's params;
  # "answers" hides the jsonb column in IntakeForm#inspect (error reports, the console).
  :intake_form, :answers,
  # The same answers by their own names, a second layer: they stay hidden if a form ever sends them outside the
  # intake_form scope (a renamed scope, a JSON request). other_notes is the patient's own story (BR-055).
  :main_symptom, :symptom_start, :severity, :current_medicines, :allergies, :other_notes,
  # BR-061: the AI summary (visit_summaries.content), which restates the answers. A regexp for the exact name: a
  # key that merely contains "content" (content_type) stays readable. Every health column is listed in
  # spec/initializers/filter_parameter_logging_spec.rb.
  /\Acontent\z/
]
