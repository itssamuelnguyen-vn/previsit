module ScheduleHelper
  # A fixed id for one day at one time, the same in every state of the cell (empty, free, booked, past), so a Turbo
  # Stream can morph the cell in place (advisor's rule, 2026-12-11). "slot-2026-12-14-0900" in the week grid,
  # "phone-slot-2026-12-14-0900" in the phone's day list: both are in the page, so they need different ids.
  def schedule_cell_id(day, time, place)
    id = "slot-#{day.iso8601}-#{time.delete(':')}"
    place == :list ? "phone-#{id}" : id
  end
end
