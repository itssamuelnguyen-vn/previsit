# Words for the AI summary's state, shared by the doctor's appointment page and the Schedule page (US-11).
module VisitSummariesHelper
  # BR-052: what a failed summary's error_code means, in the doctor's language.
  def summary_error_message(code)
    t("visit_summaries.errors.#{code}")
  end

  # US-11: the short state of an appointment's form and summary, for the Schedule page.
  def summary_state(appointment)
    form = appointment.intake_form
    return :no_form if form.nil?

    # No summary: a form sent before the AI summary existed (PR #49); nothing is backfilled.
    form.visit_summary&.status&.to_sym || :none
  end

  def urgent?(appointment)
    appointment.intake_form&.red_flags.present?
  end

  # "Summary ready, possible urgent symptoms": for a screen reader (aria-label) and the phone list.
  def summary_state_text(appointment)
    parts = [ t("visit_summaries.states.#{summary_state(appointment)}") ]
    parts << t("visit_summaries.states.urgent") if urgent?(appointment)
    parts.join(", ")
  end
end
