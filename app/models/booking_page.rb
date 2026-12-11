# What the booking page shows (owner's redesign, PR B): the doctors with their next free time, one week of days with
# the chosen day's free times by morning and afternoon, and "Your appointment". Like ScheduleWeek it loads everything
# up front (a fixed number of queries, whatever the number of doctors), so the view never queries the database.
#
# The choices come from the URL (?doctor=, ?week=, ?day=, ?slot=). A value that does not fit (unknown doctor, a broken
# week, a day with no free time, a slot that is no longer free) is ignored and the page falls back to a sensible choice.
class BookingPage
  AFTERNOON_FROM = 12 # hour: a time from 12:00 on is "afternoon"

  attr_reader :doctors, :doctors_without_times, :doctor, :week, :day, :slots, :slot, :remaining

  # `bookable` comes from AvailabilitySlotPolicy::BookableScope: only the slots this patient can book now (they are
  # at most 30 days ahead, BR-011). `remaining`: how many more appointments the patient may book (BR-022).
  def initialize(bookable:, remaining:, doctor_id: nil, week: nil, day: nil, slot_id: nil)
    @remaining = remaining
    @next_times = bookable.group(:doctor_id).minimum(:starts_at)
    all = User.doctor.joins(:doctor_profile).preload(:doctor_profile).merge(DoctorProfile.order(:display_name)).to_a
    @doctors, @doctors_without_times = all.partition { next_time(it) }
    @doctor = all.find { it.id.to_s == doctor_id.to_s } || @doctors.first

    @week = choose_week(week)
    by_day = @doctor ? bookable.where(doctor_id: @doctor.id, starts_at: @week.time_range).order(:starts_at)
                               .group_by { it.starts_at.to_date } : {}
    @open_days = by_day.keys
    @day = parse_date(day).presence_in(@open_days) || @open_days.first
    @slots = by_day.fetch(@day, [])
    @slot = @slots.find { it.id.to_s == slot_id.to_s }
  end

  # The doctor's first free time within the 30 days (BR-011), or nil.
  def next_time(doctor) = @next_times[doctor.id]

  def open_day?(day) = @open_days.include?(day)

  def morning_slots = slots.reject { afternoon?(it) }

  def afternoon_slots = slots.select { afternoon?(it) }

  # BR-022: at 3 upcoming appointments no time can be chosen; the server refuses a booking anyway.
  def can_book? = remaining.positive?

  def previous_week? = week.first_day > this_week.first_day

  # The last week that can hold a free time: slots are at most 30 days ahead (BR-011).
  def next_week? = week.next.first_day <= Time.zone.today + AvailabilitySlot::DAYS_AHEAD

  private

  def afternoon?(slot) = slot.starts_at.hour >= AFTERNOON_FROM

  def this_week = ScheduleWeek.new(Time.zone.today)

  # The week in the URL, never one before this week. Without one: the week of the doctor's next free time.
  def choose_week(param)
    first_free = @doctor && next_time(@doctor) # no doctor at all: an empty clinic
    chosen = parse_date(param) ? ScheduleWeek.from_param(param) : ScheduleWeek.new(first_free&.to_date || Time.zone.today)
    chosen.first_day < this_week.first_day ? this_week : chosen
  end

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end
end
