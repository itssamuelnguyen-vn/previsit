# The doctor's appointment page (BR-004, BR-005): the patient, the intake form and the AI summary, and the Retry
# button (BR-052). The rules of retrying live in VisitSummary#retry!; this controller checks who may ask.
class DoctorAppointmentsController < ApplicationController
  # Each Retry can cost a Gemini call: at most 5 in 10 minutes per doctor (owner's decision). Runs after sign in, so
  # Current.user is the doctor.
  rate_limit to: 5, within: 10.minutes, only: :summary_retry, by: -> { Current.user.id },
             with: -> { redirect_to schedule_appointment_path(params[:id]), alert: t("doctor_appointments.summary_retry.rate_limited"), status: :see_other }

  before_action :set_appointment

  def show
    authorize @appointment, :show_to_doctor?
    @form = @appointment.intake_form
    @summary = @form&.visit_summary
  end

  def summary_retry
    authorize @appointment, :show_to_doctor?
    # A cancelled appointment (a page left open, or a direct POST): no new summary. Said calmly, on its own page,
    # rather than "not allowed" on the home page. retry_summary? refuses it too, as a second layer.
    if @appointment.cancelled?
      return redirect_to schedule_appointment_path(@appointment), notice: t(".cancelled"), status: :see_other
    end

    authorize @appointment, :retry_summary?
    # No form or no summary yet: nothing to retry, a 404 rather than a 500.
    summary = @appointment.intake_form&.visit_summary or raise ActiveRecord::RecordNotFound

    redirect_to schedule_appointment_path(@appointment), notice: retry_notice(summary), status: :see_other
  end

  private

  # retry! is false when the summary is not failed and not stuck: say what is true now (a second click, or Try again
  # pressed in an old tab after the summary became ready). Calm, not an error.
  def retry_notice(summary)
    return t(".started") if summary.retry!

    summary.reload.ready? ? t(".already_ready") : t(".already_running")
  end

  # Through DoctorScope: another doctor's appointment, or any appointment for a patient, is a 404 (BR-004, BR-005).
  def set_appointment
    @appointment = policy_scope(Appointment, policy_scope_class: AppointmentPolicy::DoctorScope)
                   .includes(:patient, intake_form: :visit_summary, availability_slot: { doctor: :doctor_profile })
                   .find(params[:id])
  end
end
