# The doctor's Schedule page: one week of slots, viewed or edited cell by cell (BR-010 to BR-013; owner's plan for
# PR C). In edit mode a cell opens a time (POST) or closes a free one (DELETE). The rules live in AvailabilitySlot;
# this controller only reads the request, picks the week and the day, and chooses the response.
class AvailabilitySlotsController < ApplicationController
  # The booked appointment of every slot, with its patient (the cell shows the email), form and summary (US-11).
  SLOT_PRELOADS = { booked_appointment: [ :patient, { intake_form: :visit_summary } ] }.freeze

  def index
    authorize AvailabilitySlot
    @week = ScheduleWeek.from_param(params[:week])
    @edit = params[:mode] == "edit"
    @day = @week.pick_day(params[:day])
    @week.slots = own_slots.where(starts_at: @week.time_range).order(:starts_at).to_a
  end

  def create
    authorize AvailabilitySlot
    day, start_time = params.expect(availability_slot: %i[ day start_time ]).values_at(:day, :start_time)
    # The doctor is always the signed-in user, never a request parameter (BR-011).
    slot = AvailabilitySlot.new(doctor: Current.user, starts_at: starts_at_from(day, start_time))

    if slot.save_unless_overlapping
      respond_with_cell(slot.starts_at, notice: t(".created", time: l(slot.starts_at, format: :time_day)))
    else
      # Every rule error is on starts_at (BR-010 to BR-012): one message, in the status line.
      respond_with_cell(slot.starts_at, alert: slot.errors[:starts_at].first)
    end
  end

  def destroy
    # Through the scope and `.active`: another doctor's slot or a deleted slot is "not found" (404), so this page
    # never tells anyone which slot ids exist.
    slot = policy_scope(AvailabilitySlot).active.find(params[:id])
    authorize slot
    slot.soft_delete!

    respond_with_cell(slot.starts_at, notice: t(".deleted", time: l(slot.starts_at, format: :time_day)))
  rescue AvailabilitySlot::HasBooking
    # BR-013: a patient booked this time (perhaps a moment ago, while the page was open). The cell shows it booked.
    respond_with_cell(slot.starts_at, alert: t(".booked", time: l(slot.starts_at, format: :time_day)))
  end

  private

  def own_slots = policy_scope(AvailabilitySlot).active.preload(SLOT_PRELOADS)

  # With Turbo (edit mode): morph the cells of that time, in the grid and in the phone list, into their real state
  # read from the database, whatever happened (opened, closed, or refused because someone booked it), and say what
  # happened in the role="status" line. Without JavaScript: back to the same week, day and mode, with a flash.
  def respond_with_cell(starts_at, notice: nil, alert: nil)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [ turbo_stream.update("schedule-status", partial: "status", locals: { notice:, alert: }),
                               *cell_streams(starts_at) ]
      end
      format.html do
        day = starts_at&.to_date
        redirect_to availability_slots_path(week: (ScheduleWeek.new(day) if day), mode: "edit", day: day&.iso8601),
                    notice: notice, alert: alert, status: :see_other
      end
    end
  end

  # A time that did not parse has no cell: only the status line changes.
  def cell_streams(starts_at)
    return [] unless starts_at

    day = starts_at.to_date
    time = starts_at.strftime("%H:%M")
    slot = own_slots.find_by(starts_at: starts_at)
    %i[ grid list ].map do |place|
      turbo_stream.replace(helpers.schedule_cell_id(day, time, place), method: :morph, partial: "cell",
                           locals: { day:, time:, slot:, place:, edit: true })
    end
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
end
