# The patient's booking page and the booking itself (BR-020 to BR-023). The rules live in Appointment.book; this
# controller reads the choice, calls it, and picks the response.
class AppointmentsController < ApplicationController
  # "My appointments": upcoming first (soonest first), then past and cancelled ones, folded (newest first).
  def index
    authorize Appointment
    appointments = policy_scope(Appointment).includes(:intake_form, availability_slot: { doctor: :doctor_profile })
                                            .sort_by { |appointment| appointment.availability_slot.starts_at }
    @upcoming, past = appointments.partition(&:upcoming?)
    @past = past.reverse
  end

  def new
    authorize Appointment
    bookable = policy_scope(AvailabilitySlot, policy_scope_class: AvailabilitySlotPolicy::BookableScope)
    # BR-022: how many more the patient may book. Appointment.book checks it again under the patient lock.
    remaining = [ Appointment::MAX_UPCOMING - Current.user.appointments.upcoming.count, 0 ].max
    @page = BookingPage.new(bookable: bookable, remaining: remaining, doctor_id: params[:doctor], week: params[:week],
                            day: params[:day], slot_id: params[:slot])
  end

  def create
    authorize Appointment
    # Any slot id: a deleted or already booked slot is refused by Appointment.book with a clear reason. An id that
    # never existed is a 404. The patient is always the signed-in user, never a form field (BR-003).
    slot = AvailabilitySlot.find(params.expect(appointment: [ :availability_slot_id ])[:availability_slot_id])
    appointment = Appointment.book(slot: slot, patient: Current.user)

    if appointment.persisted?
      redirect_to appointments_path, notice: booked_notice(slot), status: :see_other
    else
      redirect_to book_path(doctor: slot.doctor_id, day: slot.starts_at.to_date.iso8601),
                  alert: appointment.errors.first.message, status: :see_other
    end
  end

  # BR-030 is checked by cancel! under the row lock. Through the scope: another patient's appointment, or any
  # appointment for a doctor, is a 404, so this never tells anyone which ids exist (BR-003).
  def cancel
    appointment = policy_scope(Appointment).find(params[:id])
    authorize appointment
    appointment.cancel!

    redirect_to appointments_path, notice: t(".cancelled", time: l(appointment.availability_slot.starts_at, format: :slot)),
                                   status: :see_other
  rescue Appointment::TooLateToCancel
    # The flash is plain text (escaped when shown), so the phone is plain text here; the page's own line has the link.
    redirect_to appointments_path, alert: t(".too_late_html", phone: ClinicContact::PHONE), status: :see_other
  rescue Appointment::AlreadyCancelled
    # Not a second success message: nothing changed this time.
    redirect_to appointments_path, alert: t(".already_cancelled"), status: :see_other
  end

  private

  def booked_notice(slot)
    t(".booked", time: l(slot.starts_at, format: :slot),
                 doctor: helpers.doctor_name(slot.doctor.doctor_profile&.display_name || slot.doctor.email_address))
  end
end
