# The clinic's opening hours, for the Schedule page's time axis only (owner's plan for PR C, 2026-12-10). Not a business
# rule: a doctor may still open a slot at any :00 or :30 (BR-010), and a slot outside these hours gets its own row at
# the end of the grid, so it is never hidden. A server rule for working hours is in the PRD "Later" list.
module ClinicHours
  MORNING = ("07:00"..."12:00").freeze   # starts 07:00 to 11:30
  AFTERNOON = ("13:30"..."17:00").freeze # starts 13:30 to 16:30; 12:00 to 13:30 is the lunch break

  # "HH:MM" strings compare like times, so ranges of them work.
  def self.morning_times = AvailabilitySlot::START_TIMES.select { MORNING.cover?(it) }

  def self.afternoon_times = AvailabilitySlot::START_TIMES.select { AFTERNOON.cover?(it) }

  def self.open?(time) = MORNING.cover?(time) || AFTERNOON.cover?(time)

  def self.lunch_from = MORNING.end

  def self.lunch_to = AFTERNOON.begin
end
