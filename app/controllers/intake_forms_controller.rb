# The patient's intake form for one appointment (BR-040 to BR-045, BR-054, BR-062, BR-073). The rules live in
# IntakeForm.submit; this controller reads the answers, calls it, and picks the response.
class IntakeFormsController < ApplicationController
  before_action :set_appointment

  def new
    sent = IntakeForm.sent_for?(@appointment)
    @form = IntakeForm.new(appointment: @appointment)
    authorize @form # before any redirect: every action authorizes (verify_authorized)

    if sent
      redirect_to appointment_intake_form_path(@appointment), status: :see_other
    elsif !IntakeForm.open_for?(@appointment)
      redirect_to appointments_path, alert: closed_message, status: :see_other
    end
  end

  def create
    authorize IntakeForm.new(appointment: @appointment)
    # BR-073: the summary is written in the language of this request (the URL's locale, ADR-0004).
    @form = IntakeForm.submit(appointment: @appointment, answers: form_params, locale: I18n.locale.to_s)

    if @form.persisted?
      redirect_to appointment_intake_form_path(@appointment), notice: t(".sent"), status: :see_other
    elsif @form.errors.of_kind?(:base, :already_sent)
      redirect_to appointment_intake_form_path(@appointment), alert: @form.errors.first.message, status: :see_other
    elsif @form.errors[:base].any?
      redirect_to appointments_path, alert: @form.errors.first.message, status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  def show
    @form = @appointment.intake_form or raise ActiveRecord::RecordNotFound
    authorize @form
  end

  private

  # Through the scope: another patient's appointment, or any appointment for a doctor, is a 404 (BR-003).
  def set_appointment
    @appointment = policy_scope(Appointment).includes(:intake_form, availability_slot: { doctor: :doctor_profile })
                                            .find(params[:appointment_id])
  end

  def form_params
    params.expect(intake_form: %i[ main_symptom symptom_start severity current_medicines allergies other_notes ])
  end

  # Why the form can no longer be sent, with the same words IntakeForm.submit would use.
  def closed_message
    reason = @appointment.cancelled? ? :cancelled : :too_late
    IntakeForm.new.errors.generate_message(:base, reason)
  end
end
