# The doctor's Schedule page: one week of slots, a form to add one slot, a button to delete one (BR-010 to BR-013).
# The rules live in AvailabilitySlot; this controller only reads the form, picks the week and chooses the response.
class AvailabilitySlotsController < ApplicationController
  DEFAULT_START_TIME = "09:00"

  def index
    authorize AvailabilitySlot
    @week = ScheduleWeek.from_param(params[:week])
    @slot = AvailabilitySlot.new
    # Right after adding a slot: the same day and the next half hour, to add the next one quickly. Otherwise
    # tomorrow (or the Monday of a later week) at 09:00: today's 09:00 has often passed already.
    next_slot = flash[:next_slot] || {}
    @day = next_slot["day"] || [ @week.first_day, Time.zone.tomorrow ].max
    @start_time = next_slot["start_time"] || DEFAULT_START_TIME
    load_slots
  end

  def create
    authorize AvailabilitySlot
    @day, @start_time = slot_params.values_at(:day, :start_time)
    # The doctor is always the signed-in user, never a form field (BR-011).
    @slot = AvailabilitySlot.new(doctor: Current.user, starts_at: starts_at_from(@day, @start_time))

    if @slot.save_unless_overlapping
      # String keys: the flash lives in the session cookie as JSON.
      flash[:next_slot] = { "day" => @slot.starts_at.to_date.iso8601,
                            "start_time" => AvailabilitySlot.next_start_time(@slot.starts_at.strftime("%H:%M")) }
      redirect_to availability_slots_path(week: ScheduleWeek.new(@slot.starts_at.to_date)),
                  notice: t(".created"), status: :see_other
    else
      @week = @slot.starts_at ? ScheduleWeek.new(@slot.starts_at.to_date) : ScheduleWeek.from_param(nil)
      load_slots
      render :index, status: :unprocessable_content
    end
  end

  def destroy
    # Through the scope and `.active`: another doctor's slot or a deleted slot is "not found" (404), so this page
    # never tells anyone which slot ids exist.
    slot = policy_scope(AvailabilitySlot).active.find(params[:id])
    authorize slot
    week = ScheduleWeek.new(slot.starts_at.to_date)
    slot.soft_delete!

    redirect_to availability_slots_path(week: week), notice: t(".deleted"), status: :see_other
  rescue AvailabilitySlot::HasBooking
    # BR-013: a patient booked this slot (perhaps a moment ago, while the page was open).
    redirect_to availability_slots_path(week: week), alert: t(".booked"), status: :see_other
  end

  private

  def slot_params
    params.expect(availability_slot: %i[ day start_time ])
  end

  # "2026-12-16" + "09:30" -> 09:30 in Asia/Ho_Chi_Minh (BR-014). A day that does not exist or a broken time gives
  # nil, so the model says "Please choose a start time." instead of a 500. A time off the grid ("09:15") is kept,
  # so the model gives the BR-010 message.
  def starts_at_from(day, start_time)
    return unless start_time.to_s.match?(/\A\d{2}:\d{2}\z/)

    date = Date.iso8601(day.to_s)
    hour, min = start_time.split(":").map(&:to_i)
    Time.zone.local(date.year, date.month, date.day, hour, min)
  rescue Date::Error, ArgumentError
    nil
  end

  # The week's slots with their booked appointments, forms and summaries (US-11), in a fixed number of queries
  # whatever the number of slots; the view reads only @week.
  def load_slots
    @week.slots = policy_scope(AvailabilitySlot).active.where(starts_at: @week.time_range).order(:starts_at)
                                                .preload(booked_appointment: { intake_form: :visit_summary }).to_a
  end
end
