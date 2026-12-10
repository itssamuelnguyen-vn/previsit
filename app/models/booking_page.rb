# What the booking page shows (docs/design/index.html, "Choose a doctor and book"): every doctor with the number of
# free times, the chosen doctor's days, the free times of the chosen day, and the chosen time. Like ScheduleWeek it
# loads everything up front (three queries), so the view never queries the database.
#
# The choices come from the URL (?doctor=, ?day=, ?slot=). A value that does not fit (unknown doctor, a day with no
# free time, a slot that is no longer free) is ignored and the page falls back to a sensible choice.
class BookingPage
  attr_reader :doctors, :doctor, :days, :day, :slots, :slot

  # `bookable` comes from AvailabilitySlotPolicy::BookableScope: only the slots this patient can book now.
  def initialize(bookable:, doctor_id: nil, day: nil, slot_id: nil)
    @free_counts = bookable.group(:doctor_id).count
    @doctors = User.doctor.joins(:doctor_profile).preload(:doctor_profile).merge(DoctorProfile.order(:display_name)).to_a
    @doctor = @doctors.find { |d| d.id.to_s == doctor_id.to_s } || @doctors.find { |d| free_count(d).positive? }

    by_day = @doctor ? bookable.where(doctor_id: @doctor.id).order(:starts_at).group_by { |s| s.starts_at.to_date } : {}
    @days = by_day.keys
    @day = parse_date(day).presence_in(@days) || @days.first
    @slots = by_day.fetch(@day, [])
    @slot = @slots.find { |s| s.id.to_s == slot_id.to_s }
  end

  def free_count(doctor) = @free_counts.fetch(doctor.id, 0)

  private

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end
end
