# The patient's booking page and the booking itself (BR-020 to BR-023). The rules live in Appointment.book; this
# controller reads the choice, calls it, and picks the response.
class AppointmentsController < ApplicationController
  def new
    authorize Appointment
    bookable = policy_scope(AvailabilitySlot, policy_scope_class: AvailabilitySlotPolicy::BookableScope)
    @page = BookingPage.new(bookable: bookable,
                            doctor_id: params[:doctor], day: params[:day], slot_id: params[:slot])
  end

  def create
    authorize Appointment
    # Any slot id: a deleted or already booked slot is refused by Appointment.book with a clear reason. An id that
    # never existed is a 404. The patient is always the signed-in user, never a form field (BR-003).
    slot = AvailabilitySlot.find(params.expect(appointment: [ :availability_slot_id ])[:availability_slot_id])
    appointment = Appointment.book(slot: slot, patient: Current.user)

    if appointment.persisted?
      # "My appointments" comes in the next PR; until then the home page shows the confirmation.
      redirect_to root_path, notice: booked_notice(slot), status: :see_other
    else
      redirect_to book_path(doctor: slot.doctor_id, day: slot.starts_at.to_date.iso8601),
                  alert: appointment.errors.first.message, status: :see_other
    end
  end

  private

  def booked_notice(slot)
    t(".booked", time: l(slot.starts_at, format: :slot),
                 doctor: helpers.doctor_name(slot.doctor.doctor_profile&.display_name || slot.doctor.email_address))
  end
end
