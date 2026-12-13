# Takes the README's screenshots (docs/screenshots/*.png) from the app running in development with the demo seeds,
# so they can be taken again in one command when the UI changes. Development only:
#
#   bin/rails db:seed:replant                      # deletes the development data, then plants the demo seeds
#   bin/dev                                        # in another terminal
#   bin/rails runner script/screenshots.rb         # or: ... script/screenshots.rb http://localhost:3000
#
# It signs in with the demo buttons ("Try as a patient / doctor", DEMO_LOGIN is on in development), reads ids from the
# development database, and never sends a form or books a time: the pages are only filled in. Chrome comes from
# Selenium Manager (selenium-webdriver, the test group's gem). Every name and answer on the pages is fake (BR-060).
require "selenium-webdriver"

abort "Development only: the script reads ids from the development database." unless Rails.env.development?

BASE = ARGV.first || "http://localhost:3000"
OUT = Rails.root.join("docs/screenshots")
DESKTOP = { width: 1280, height: 800, deviceScaleFactor: 1, mobile: false }.freeze
PHONE = { width: 375, height: 812, deviceScaleFactor: 2, mobile: true }.freeze

include Rails.application.routes.url_helpers

lan = User.find_by!(email_address: "doctor1@example.com")
patient1 = User.find_by!(email_address: DemoAccounts::PATIENTS.keys.first)

# The first free time from two days ahead (so no "less than 2 hours" notice), on a day with several free times.
free = AvailabilitySlot.active.includes(:booked_appointment).where(doctor: lan, starts_at: 2.days.from_now..)
                       .order(:starts_at).reject(&:booked_appointment)
slot = free.group_by { it.starts_at.to_date }.values.find { it.size >= 3 }&.first or abort "No free time: run the seeds."
booking = { doctor: lan.id, week: slot.starts_at.to_date.iso8601, day: slot.starts_at.to_date.iso8601, slot: slot.id }

no_form = Appointment.booked.where(patient: patient1).where.missing(:intake_form).first or abort "No appointment without a form."
summary = VisitSummary.ready.joins(:intake_form).where(intake_forms: { locale: "en" }).where.not(content: "").first or
  abort "No English summary with AI points: run the seeds."

def browser(metrics)
  options = Selenium::WebDriver::Chrome::Options.new(args: %w[--headless=new --hide-scrollbars --force-color-profile=srgb])
  driver = Selenium::WebDriver.for(:chrome, options: options)
  driver.execute_cdp("Emulation.setDeviceMetricsOverride", **metrics)
  driver
end

def sign_in(driver, role)
  driver.navigate.to "#{BASE}/en"
  driver.find_element(css: "form[action$='/demo_login/#{role}'] [type=submit]").click
  Selenium::WebDriver::Wait.new(timeout: 10).until { !driver.current_url.chomp("/").end_with?("/en") }
end

def visit(driver, path)
  driver.navigate.to "#{BASE}#{path}"
  Selenium::WebDriver::Wait.new(timeout: 10).until { driver.execute_script("return document.fonts.status") == "loaded" }
end

# `from`: the id of the element to scroll to, for a part of the page below the first screen.
def shot(driver, name, from: nil)
  driver.execute_script("document.activeElement?.blur(); window.scrollTo(0, 0)")
  driver.execute_script("document.getElementById(arguments[0]).scrollIntoView(); window.scrollBy(0, -16)", from) if from
  driver.save_screenshot(OUT.join("#{name}.png").to_s)
  puts "docs/screenshots/#{name}.png"
end

def fill(driver, answers)
  answers.each do |field, value|
    element = driver.find_element(id: "intake_form_#{field}")
    element.tag_name == "select" ? Selenium::WebDriver::Support::Select.new(element).select_by(:value, value) : element.send_keys(value)
  end
end

FileUtils.mkdir_p(OUT)

patient = browser(DESKTOP)
begin
  sign_in(patient, "patient")
  visit(patient, book_path(locale: "en", **booking))
  shot(patient, "1-book")

  visit(patient, new_appointment_intake_form_path(no_form, locale: "en"))
  fill(patient, main_symptom: "Headache and a blocked nose", symptom_start: "4_7_days",
                other_notes: "It is worse in the morning and when I bend down. I have had a cold for a week.")
  patient.find_element(css: "input[name='intake_form[severity]'][value='4']").find_element(xpath: "..").click
  shot(patient, "2-intake-form")
ensure
  patient.quit
end

doctor = browser(DESKTOP)
begin
  sign_in(doctor, "doctor")
  visit(doctor, schedule_appointment_path(summary.intake_form.appointment_id, locale: "en"))
  shot(doctor, "3-doctor-summary")

  visit(doctor, availability_slots_path(locale: "en", week: summary.intake_form.appointment.availability_slot.starts_at.to_date.iso8601))
  shot(doctor, "4-schedule")
ensure
  doctor.quit
end

phone = browser(PHONE)
begin
  sign_in(phone, "patient")
  visit(phone, book_path(locale: "vi", **booking))
  # The day strip and the times, with the confirm bar that stays at the bottom of a phone's screen.
  shot(phone, "5-book-phone-vi", from: "booking-days-title")
ensure
  phone.quit
end
