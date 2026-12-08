# One week of a doctor's Schedule page (Monday to Sunday, Asia/Ho_Chi_Minh). A plain Ruby object, not a table:
# it groups slots that are already loaded, so the view never queries the database.
class ScheduleWeek
  attr_reader :first_day

  # "2026-12-16" gives the week of Monday 14 December. A missing or broken value gives the current week.
  def self.from_param(value)
    day = begin
      Date.iso8601(value.to_s)
    rescue Date::Error
      Time.zone.today
    end
    new(day)
  end

  def initialize(day)
    @first_day = day.beginning_of_week(:monday)
  end

  def days = (first_day..last_day).to_a

  def last_day = first_day + 6

  # Midnight Monday to midnight next Monday in Time.zone, for `where(starts_at: week.time_range)`.
  def time_range = first_day.in_time_zone...(last_day + 1).in_time_zone

  def previous = ScheduleWeek.new(first_day - 7)

  def next = ScheduleWeek.new(first_day + 7)

  def to_param = first_day.iso8601

  def current? = first_day == Time.zone.today.beginning_of_week(:monday)

  def today?(day) = day == Time.zone.today

  # Call once with the week's slots before the view reads `times` and `slot_at`.
  def slots=(slots)
    @slots_by_cell = slots.index_by { |slot| [ slot.starts_at.to_date, clock(slot.starts_at) ] }
  end

  def empty? = @slots_by_cell.empty?

  # Rows of the grid: only the times ("09:30") that have a slot this week (the owner's choice, 2026-12-08).
  def times = @slots_by_cell.keys.map(&:last).uniq.sort

  def slot_at(day, time) = @slots_by_cell[[ day, time ]]

  def slots_on(day) = times.filter_map { |time| slot_at(day, time) }

  private

  def clock(time) = time.strftime("%H:%M")
end
