require "rails_helper"

# The doctor's Schedule page (owner's plan for PR C): GET /schedule (a week, "View" or ?mode=edit), POST /schedule
# (open one time), DELETE /schedule/:id (close one free time). In edit mode Turbo sends these from a cell and gets
# Turbo Streams back; without JavaScript they redirect.
RSpec.describe "Availability slots (Schedule page)", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
  end

  def html = Nokogiri::HTML(response.body)

  # What Turbo sends with a form submission: it accepts a Turbo Stream, and HTML too.
  def turbo_stream_headers = { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" }

  # Tuesday 8 Dec 2026, 10:00 in Vietnam. The current week is Mon 7 – Sun 13 Dec.
  before { travel_to Time.zone.local(2026, 12, 8, 10, 0) }

  let(:doctor) { create(:user, :doctor, password: "fixture-pass-123") }
  let(:other_doctor) { create(:user, :doctor) }
  let(:patient) { create(:user, password: "fixture-pass-123") }

  def at(day, hour, min = 0) = Time.zone.local(2026, 12, day, hour, min)

  # The cell of one day and time: "slot-2026-12-10-0930" in the grid, "phone-slot-..." in the phone list.
  def cell(day, time, place = :grid)
    id = "slot-2026-12-#{format('%02d', day)}-#{time.delete(':')}"
    html.at_css("##{place == :list ? "phone-#{id}" : id}")
  end

  describe "GET /schedule" do
    it "sends a signed-out visitor to sign in" do
      get availability_slots_path

      expect(response).to redirect_to(new_session_path)
    end

    it "does not let a patient in", :aggregate_failures do
      sign_in_as(patient)
      get availability_slots_path

      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(html.at_css("#flash-alert").text).to include("You don't have permission to do that.")
    end

    # rescue_from runs outside the around_action that sets the locale, so the handler must set it again.
    it "keeps Vietnamese when it sends a patient away from /vi/schedule", :aggregate_failures do
      sign_in_as(patient)
      get availability_slots_path(locale: :vi)

      expect(response).to redirect_to(root_path(locale: :vi))
      follow_redirect!
      expect(html.at_css("#flash-alert").text).to include("Bạn không có quyền thực hiện việc này.")
    end

    # The Referer is the forbidden page itself: "redirect back" would send the patient to it again and again.
    it "sends a patient to the home page once, even when the Referer is the Schedule page (no redirect loop)",
       :aggregate_failures do
      sign_in_as(patient)
      get availability_slots_path(week: "2026-12-14"),
          headers: { "Referer" => "http://www.example.com/en/schedule?week=2026-12-14" }

      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(response).to have_http_status(:ok)
      expect(html.at_css("#flash-alert").text).to include("You don't have permission to do that.")
    end

    context "when a doctor opens it" do
      let!(:free) { create(:availability_slot, doctor: doctor, starts_at: at(10, 9, 30)) }

      before { sign_in_as(doctor) }

      it "shows only this doctor's active slots of the week", :aggregate_failures do
        create(:availability_slot, :deleted, doctor: doctor, starts_at: at(11, 14))
        create(:availability_slot, doctor: other_doctor, starts_at: at(9, 15))
        get availability_slots_path

        expect(response).to have_http_status(:ok)
        expect(cell(10, "09:30").text).to include("Free")
        expect(cell(11, "14:00").text.strip).to be_empty
        expect(cell(9, "15:00").text.strip).to be_empty
      end

      describe "the time axis (ClinicHours, UI only)" do
        def row_times = html.css("#week-grid tbody tr").map { it["data-row-time"] || "lunch" }

        it "has a row every 30 minutes from 07:00 to 16:30, with the lunch band in place of 12:00 to 13:00",
           :aggregate_failures do
          get availability_slots_path

          expect(row_times).to eq(%w[07:00 07:30 08:00 08:30 09:00 09:30 10:00 10:30 11:00 11:30 lunch
                                     13:30 14:00 14:30 15:00 15:30 16:00 16:30])
          expect(html.at_css("#week-grid [data-row-lunch]").text).to include("Lunch break 12:00–13:30")
        end

        it "adds a row at the end for each other time that has a slot that week, so no slot is hidden", :aggregate_failures do
          create(:availability_slot, doctor: doctor, starts_at: at(11, 18))
          create(:availability_slot, doctor: doctor, starts_at: at(12, 12, 30))
          get availability_slots_path

          expect(row_times.last(3)).to eq(%w[16:30 12:30 18:00])
          expect(cell(11, "18:00").text).to include("Free")
        end
      end

      it "gives each cell the same id in View and in edit mode, and the button one id whether it opens or closes",
         :aggregate_failures do
        get availability_slots_path
        expect(cell(10, "09:30")).to be_present
        expect(cell(10, "09:30", :list)).to be_nil # the phone list shows today (8 Dec), not 10 Dec

        get availability_slots_path(mode: "edit", day: "2026-12-10")
        expect(cell(10, "09:30").at_css("button")["id"]).to eq("slot-2026-12-10-0930-button") # closes (free)
        expect(cell(10, "10:00").at_css("button")["id"]).to eq("slot-2026-12-10-1000-button") # opens (empty)
        expect(cell(10, "09:30", :list).at_css("button")["id"]).to eq("phone-slot-2026-12-10-0930-button")
      end

      describe "View mode" do
        it "has no button that changes data, in the grid or the phone list" do
          get availability_slots_path(day: "2026-12-10")

          expect(html.css("#week-grid form, #week-list form")).to be_empty
        end

        it "lists only the chosen day's slots on a phone", :aggregate_failures do
          get availability_slots_path(day: "2026-12-10")

          expect(html.css("#week-list div[id^='phone-slot-']").map { it["id"] }).to eq([ "phone-slot-2026-12-10-0930" ])
          get availability_slots_path(day: "2026-12-11")
          expect(html.at_css("#week-list").text).to include("No time slots on this day.")
        end

        it "shows an empty state with a way into edit mode for a week with no slots", :aggregate_failures do
          get availability_slots_path(week: "2026-12-21")

          expect(html.at_css("#week-grid")).to be_nil
          expect(html.at_css(".empty-state").text).to include("No time slots in this week")
          expect(html.at_css(".empty-state a")["href"]).to eq(availability_slots_path(week: "2026-12-21", mode: "edit", locale: :en))
        end
      end

      describe "edit mode (?mode=edit)" do
        def forms_in(selector) = html.css("#{selector} form")

        it "opens an empty future time with a POST of its day and time", :aggregate_failures do
          get availability_slots_path(mode: "edit")

          form = cell(10, "10:00").at_css("form")
          expect(form["action"]).to eq(availability_slots_path(locale: :en))
          expect(form.at_css("input[name='availability_slot[day]']")["value"]).to eq("2026-12-10")
          expect(form.at_css("input[name='availability_slot[start_time]']")["value"]).to eq("10:00")
          expect(form.at_css("button")["aria-label"]).to eq("Open 10:00, Thu 10 Dec")
        end

        it "closes a free future time with a DELETE, and no confirm dialog (owner's choice)", :aggregate_failures do
          get availability_slots_path(mode: "edit")

          form = cell(10, "09:30").at_css("form")
          expect(form["action"]).to eq(availability_slot_path(free, locale: :en))
          expect(form.at_css("input[name='_method']")["value"]).to eq("delete")
          expect(form["data-turbo-confirm"]).to be_nil
          expect(form.at_css("button")["aria-label"]).to eq("Close 09:30, Thu 10 Dec")
        end

        it "locks a button while it is sent, against a double click", :aggregate_failures do
          get availability_slots_path(mode: "edit")

          buttons = html.css("#week-grid form button, #week-list form button")
          expect(buttons).not_to be_empty
          expect(buttons.map { it["data-turbo-submits-with"] }.uniq).to eq([ "…" ])
        end

        it "BR-011: offers nothing for a time that has passed or is more than 30 days ahead", :aggregate_failures do
          create(:availability_slot, doctor: doctor, starts_at: at(8, 11))
          travel_to at(8, 11, 15) # the 11:00 slot has started
          get availability_slots_path(mode: "edit")

          expect(cell(8, "09:00").at_css("form")).to be_nil # empty and past
          expect(cell(8, "11:00").at_css("form")).to be_nil # free but started
          expect(cell(8, "11:00").text).to include("Past")
          expect(cell(8, "11:30").at_css("form")).to be_present

          get availability_slots_path(mode: "edit", week: "2027-01-04") # 7 Jan is day 30, 8 Jan is day 31
          expect(cell_in_january(7, "09:00").at_css("form")).to be_present
          expect(cell_in_january(8, "09:00").at_css("form")).to be_nil
        end

        def cell_in_january(day, time) = html.at_css("#slot-2027-01-#{format('%02d', day)}-#{time.delete(':')}")

        # BR-013: a booked time cannot be closed. The server refuses it too (see DELETE below).
        it "BR-013: makes a booked time not clickable, in the grid and the phone list", :aggregate_failures do
          booked = create(:availability_slot, doctor: doctor, starts_at: at(8, 14))
          create(:appointment, availability_slot: booked)
          get availability_slots_path(mode: "edit")

          [ cell(8, "14:00"), cell(8, "14:00", :list) ].each do |booked_cell|
            expect(booked_cell.css("form, a, button")).to be_empty
            expect(booked_cell.text).to include("A booked time cannot be closed.")
          end
        end

        it "shows the grid for an empty week, so the doctor can open times", :aggregate_failures do
          get availability_slots_path(week: "2026-12-21", mode: "edit")

          expect(html.at_css(".empty-state")).to be_nil
          expect(cell(21, "09:00").at_css("form")).to be_present
        end

        it "shows \"Free\" again with a close button when the appointment was cancelled (BR-031)" do
          create(:appointment, :cancelled, availability_slot: free)
          get availability_slots_path(mode: "edit")

          expect(cell(10, "09:30").at_css("input[name='_method'][value='delete']")).to be_present
        end

        it "lists every time of the chosen day on a phone, with Open or Close", :aggregate_failures do
          get availability_slots_path(mode: "edit", day: "2026-12-10")

          expect(html.css("#week-list div[id^='phone-slot-2026-12-10-']").size).to eq(17)
          expect(cell(10, "09:30", :list).at_css("button").text).to eq("Close")
          expect(cell(10, "10:00", :list).at_css("button").text).to eq("Open")
        end

        it "keeps the mode in the week and day links", :aggregate_failures do
          get availability_slots_path(mode: "edit")

          expect(html.at_css("nav a[href*='week=2026-12-14']")["href"]).to include("mode=edit")
          expect(html.css("#schedule-days a").map { it["href"] }).to all(include("mode=edit"))
        end
      end

      # Advisor's check of #54: Turbo disables the sent button, so the browser drops the focus; the Stimulus controller
      # puts it back after the stream. Its behaviour needs a browser (manual check in the PR); this pins the wiring.
      it "puts the grid and the phone list under the focus controller, listening to Turbo's events", :aggregate_failures do
        get availability_slots_path(mode: "edit")

        wrapper = html.at_css("[data-controller='schedule-focus']")
        expect(wrapper.at_css("#week-grid")).to be_present
        expect(wrapper.at_css("#week-list")).to be_present
        expect(wrapper["data-action"].split).to contain_exactly(
          "turbo:submit-start->schedule-focus#remember", "turbo:before-stream-render@document->schedule-focus#wrapRender"
        )
      end

      it "has a role=\"status\" line in the page, empty at first", :aggregate_failures do
        get availability_slots_path(mode: "edit")

        expect(html.at_css("#schedule-status")["role"]).to eq("status")
        expect(html.at_css("#schedule-status").text.strip).to be_empty
      end

      it "marks the chosen mode", :aggregate_failures do
        get availability_slots_path
        expect(html.at_css("#schedule-modes a[aria-current='true']").text).to eq("View")

        get availability_slots_path(mode: "edit")
        expect(html.at_css("#schedule-modes a[aria-current='true']").text).to eq("Open and close times")
      end

      describe "a booked time" do
        let(:appointment) do
          create(:appointment, availability_slot: create(:availability_slot, doctor: doctor, starts_at: at(11, 9)),
                               patient: create(:user, email_address: "minh.tran@example.com"))
        end

        def link = cell(11, "09:00").at_css("a[href='#{schedule_appointment_path(appointment, locale: :en)}']")

        it "opens its appointment page in View, past ones too", :aggregate_failures do
          past = create(:appointment, availability_slot: create(:availability_slot, doctor: doctor, starts_at: at(8, 11)))
          travel_to at(8, 12) # the visit is over
          get availability_slots_path

          expect(cell(8, "11:00").at_css("a")["href"]).to eq(schedule_appointment_path(past, locale: :en))
        end

        it "shows the patient's email up to \"@\", with the whole email in its title", :aggregate_failures do
          appointment
          get availability_slots_path

          expect(link.text).to include("minh.tran")
          expect(link.text).not_to include("@example.com")
          expect(link["title"]).to eq("minh.tran@example.com")
          expect(link["aria-label"]).to include("minh.tran@example.com")
        end

        # US-11: the state of the form and the summary.
        it "says the summary state in the cell and in the link's aria-label", :aggregate_failures do
          create(:visit_summary, :ready, intake_form: create(:intake_form, appointment: appointment))
          get availability_slots_path

          expect(link.text.squish).to include("Summary ready")
          expect(link["aria-label"]).to eq("Booked, 09:00, Fri 11 Dec, minh.tran@example.com: Summary ready. Open the appointment.")
        end

        # 1) A form sent before the AI summary existed has none: not "pending".
        it "says \"No summary\" for a sent form without a summary", :aggregate_failures do
          create(:intake_form, appointment: appointment)
          get availability_slots_path

          expect(link.text.squish).to include("No summary")
          expect(link.text.squish).not_to include("Summary pending")
        end

        it "says when there is no form yet" do
          appointment
          get availability_slots_path

          expect(link.text.squish).to include("No form")
        end

        it "BR-054: marks possible urgent symptoms with a red border and \"! Urgent\", and in words for a screen reader",
           :aggregate_failures do
          create(:visit_summary, intake_form: create(:intake_form, appointment: appointment, main_symptom: "Chest pain"))
          get availability_slots_path

          expect(link["class"]).to include("border-urgent")
          expect(link.text).to include("! Urgent")
          expect(link["aria-label"]).to include("possible urgent symptoms")
        end

        it "has no urgent mark without red flags", :aggregate_failures do
          create(:visit_summary, intake_form: create(:intake_form, appointment: appointment))
          get availability_slots_path

          expect(link["class"]).not_to include("border-urgent")
          expect(link.text).not_to include("! Urgent")
        end

        it "is in Vietnamese under /vi" do
          create(:visit_summary, :ready, intake_form: create(:intake_form, appointment: appointment))
          get availability_slots_path(locale: :vi)

          expect(cell(11, "09:00").at_css("a")["aria-label"]).to start_with("Đã đặt, 09:00, Thứ 6 11/12, minh.tran@example.com")
        end
      end

      # ScheduleWeek gets the slots, their patients, forms and summaries up front; a query per slot would fail this.
      it "runs the same number of queries with more booked slots (no N+1)" do
        def queries_for_page
          count = 0
          counter = ->(*, payload) { count += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get availability_slots_path(mode: "edit") }
          count
        end

        create(:visit_summary, intake_form: create(:intake_form, appointment: create(:appointment, availability_slot: free)))
        before_more = queries_for_page
        [ 10, 11, 14 ].each do |hour|
          booked = create(:appointment, availability_slot: create(:availability_slot, doctor: doctor, starts_at: at(11, hour)))
          create(:visit_summary, :ready, intake_form: create(:intake_form, appointment: booked))
        end

        expect(queries_for_page).to eq(before_more)
      end

      describe "the day shown on a phone (owner's choice, 2026-12-11)" do
        def chosen_day = html.at_css("#schedule-days a[aria-current='true']")["href"][/day=([\d-]+)/, 1]

        it "is today in the current week, marked as the current date", :aggregate_failures do
          get availability_slots_path

          expect(chosen_day).to eq("2026-12-08")
          expect(html.at_css("#week-list [aria-current='date']").text).to include("Tuesday 8 December")
        end

        it "is Monday in another week" do
          get availability_slots_path(week: "2026-12-14", mode: "edit")

          expect(chosen_day).to eq("2026-12-14")
        end

        it "is the day in ?day= when it is in the week, else the default", :aggregate_failures do
          get availability_slots_path(day: "2026-12-11")
          expect(chosen_day).to eq("2026-12-11")

          get availability_slots_path(day: "2026-12-20")
          expect(chosen_day).to eq("2026-12-08")
        end
      end

      it "marks today in the week grid" do
        get availability_slots_path

        expect(html.css("#week-grid [aria-current='date']").map(&:text).join).to include("Tue")
      end

      it "offers \"This week\" only when another week is shown", :aggregate_failures do
        get availability_slots_path
        expect(html.css("nav a").map(&:text)).not_to include("This week")

        get availability_slots_path(week: "2026-12-21")
        this_week = html.css("nav a").find { it.text == "This week" }
        expect(this_week["href"]).to eq(availability_slots_path(locale: :en))
      end

      it "shows another week from ?week=, starting on its Monday" do
        create(:availability_slot, doctor: doctor, starts_at: at(15, 8))
        get availability_slots_path(week: "2026-12-16")

        expect(cell(15, "08:00").text).to include("Free")
      end

      it "falls back to the current week when ?week= is not a date" do
        get availability_slots_path(week: "not-a-date")

        expect(cell(10, "09:30").text).to include("Free")
      end

      it "is in Vietnamese under /vi", :aggregate_failures do
        get availability_slots_path(locale: :vi, mode: "edit")

        expect(html.at_css("h1").text).to eq("Lịch làm việc")
        expect(cell(10, "09:30").text).to include("Trống")
        expect(html.at_css("#week-grid [data-row-lunch]").text).to include("Nghỉ trưa 12:00–13:30")
      end

      it "marks the Schedule link in the header and the phone menu as the current page" do
        get availability_slots_path

        expect(html.css("header a[aria-current='page']").map { it["href"] }).to eq([ "/en/schedule", "/en/schedule" ])
      end
    end

    it "does not mark the Schedule link as current on another page" do
      sign_in_as(doctor)
      get root_path

      expect(html.css("header a[aria-current]")).to be_empty
    end
  end

  # One Turbo Stream "replace" with morph per place (grid and phone list), and an "update" of the status line.
  def stream(target) = html.at_css("turbo-stream[target='#{target}']")

  def expect_cell_streams(day_time)
    %W[slot-#{day_time} phone-slot-#{day_time}].each do |target|
      expect(stream(target)["action"]).to eq("replace")
      expect(stream(target)["method"]).to eq("morph")
      expect(stream(target).at_css("##{target}")).to be_present # the same id, so morph keeps the element
    end
  end

  def status_text = stream("schedule-status").text.strip

  describe "POST /schedule (open a time)" do
    def open_time(day:, start_time:, headers: {}, **extra)
      post availability_slots_path, params: { availability_slot: { day: day, start_time: start_time, **extra } },
                                    headers: headers
    end

    context "when signed in as a doctor" do
      before { sign_in_as(doctor) }

      it "with Turbo: opens the time in Vietnam, morphs its cells and says so in the status line", :aggregate_failures do
        expect { open_time(day: "2026-12-16", start_time: "09:30", headers: turbo_stream_headers) }
          .to change(AvailabilitySlot, :count).by(1)

        expect(AvailabilitySlot.last).to have_attributes(doctor: doctor, starts_at: at(16, 9, 30))
        expect(response.media_type).to eq("text/vnd.turbo-stream.html")
        expect(status_text).to eq("Opened 09:30, Wed 16 Dec.")
        expect_cell_streams("2026-12-16-0930")
        new_cell = stream("slot-2026-12-16-0930").at_css("#slot-2026-12-16-0930")
        expect(new_cell.at_css("button")["id"]).to eq("slot-2026-12-16-0930-button") # the same button id as before
        expect(new_cell.at_css("form")["action"]).to eq(availability_slot_path(AvailabilitySlot.last, locale: :en))
      end

      it "says it in Vietnamese under /vi" do
        post availability_slots_path(locale: :vi), params: { availability_slot: { day: "2026-12-14", start_time: "09:00" } },
                                                   headers: turbo_stream_headers

        expect(status_text).to eq("Đã mở 09:00, Thứ 2 14/12.")
      end

      it "without JavaScript: opens it and goes back to the same week and day in edit mode", :aggregate_failures do
        open_time(day: "2026-12-16", start_time: "09:30")

        expect(response).to redirect_to(availability_slots_path(week: "2026-12-14", mode: "edit", day: "2026-12-16"))
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to include("Opened 09:30, Wed 16 Dec.")
      end

      it "BR-011: always opens the time for the signed-in doctor, whatever doctor_id is sent" do
        open_time(day: "2026-12-16", start_time: "09:30", doctor_id: other_doctor.id)

        expect(AvailabilitySlot.last.doctor).to eq(doctor)
      end

      it "BR-012: an overlap (opened a moment ago in another tab) says so and shows the cell as it is, not a 500",
         :aggregate_failures do
        create(:availability_slot, doctor: doctor, starts_at: at(16, 9, 30))

        expect { open_time(day: "2026-12-16", start_time: "09:30", headers: turbo_stream_headers) }
          .not_to change(AvailabilitySlot, :count)
        expect(status_text).to eq("You already have a time slot at this time.")
        expect(stream("slot-2026-12-16-0930").text).to include("Free")
      end

      it "BR-012: without JavaScript, the overlap comes back as an alert" do
        create(:availability_slot, doctor: doctor, starts_at: at(16, 9, 30))
        open_time(day: "2026-12-16", start_time: "09:30")
        follow_redirect!

        expect(html.at_css("#flash-alert").text).to include("You already have a time slot at this time.")
      end

      it "BR-011: refuses a time that has passed, in the status line", :aggregate_failures do
        open_time(day: "2026-12-08", start_time: "09:00", headers: turbo_stream_headers)

        expect(status_text).to eq("This time has already passed. Please choose a later time.")
        expect(stream("slot-2026-12-08-0900").at_css("form")).to be_nil
      end

      it "BR-010: refuses a start off the grid sent by hand" do
        open_time(day: "2026-12-16", start_time: "09:15", headers: turbo_stream_headers)

        expect(status_text).to eq("A time slot starts on the hour or half hour, for example 09:00 or 09:30.")
      end

      it "treats a day that does not exist as a missing time, not a 500, and morphs no cell", :aggregate_failures do
        open_time(day: "2026-02-30", start_time: "09:00", headers: turbo_stream_headers)

        expect(response).to have_http_status(:ok)
        expect(status_text).to eq("Please choose a start time.")
        expect(html.css("turbo-stream[action='replace']")).to be_empty
      end
    end

    it "does not let a patient open a time" do
      sign_in_as(patient)

      expect { open_time(day: "2026-12-16", start_time: "09:30") }.not_to change(AvailabilitySlot, :count)
    end
  end

  describe "DELETE /schedule/:id (close a free time)" do
    let!(:slot) { create(:availability_slot, doctor: doctor, starts_at: at(16, 9, 30)) }

    it "BR-013 with Turbo: soft deletes the doctor's own slot, morphs its cells back to \"open\" and says so",
       :aggregate_failures do
      sign_in_as(doctor)
      delete availability_slot_path(slot), headers: turbo_stream_headers

      expect(slot.reload).to be_deleted
      expect(status_text).to eq("Closed 09:30, Wed 16 Dec.")
      expect_cell_streams("2026-12-16-0930")
      new_cell = stream("slot-2026-12-16-0930").at_css("#slot-2026-12-16-0930")
      expect(new_cell.at_css("button")["id"]).to eq("slot-2026-12-16-0930-button")
      expect(new_cell.at_css("form")["action"]).to eq(availability_slots_path(locale: :en)) # now it opens
    end

    it "without JavaScript: closes it and goes back to the same week and day in edit mode", :aggregate_failures do
      sign_in_as(doctor)
      delete availability_slot_path(slot)

      expect(response).to redirect_to(availability_slots_path(week: "2026-12-14", mode: "edit", day: "2026-12-16"))
      follow_redirect!
      expect(html.at_css("#flash-notice").text).to include("Closed 09:30, Wed 16 Dec.")
    end

    # The page may be old: a patient booked the time after the doctor opened it.
    it "BR-013: refuses to close a booked slot, says why and shows the cell as booked", :aggregate_failures do
      create(:appointment, availability_slot: slot)
      sign_in_as(doctor)
      delete availability_slot_path(slot), headers: turbo_stream_headers

      expect(slot.reload).not_to be_deleted
      expect(status_text).to eq("09:30, Wed 16 Dec is booked, so it cannot be closed.")
      expect(stream("slot-2026-12-16-0930").css("form, button")).to be_empty
    end

    it "BR-013: without JavaScript, the refusal comes back as an alert" do
      create(:appointment, availability_slot: slot)
      sign_in_as(doctor)
      delete availability_slot_path(slot)
      follow_redirect!

      expect(html.at_css("#flash-alert").text).to include("09:30, Wed 16 Dec is booked, so it cannot be closed.")
    end

    it "BR-013: gives 404 for another doctor's slot and leaves it alone", :aggregate_failures do
      sign_in_as(other_doctor.tap { it.update!(password: "fixture-pass-123") })
      delete availability_slot_path(slot), headers: turbo_stream_headers

      expect(response).to have_http_status(:not_found)
      expect(slot.reload).not_to be_deleted
    end

    it "BR-013: gives 404 for a slot that is already deleted", :aggregate_failures do
      slot.soft_delete!
      sign_in_as(doctor)

      expect { delete availability_slot_path(slot) }.not_to change { slot.reload.deleted_at }
      expect(response).to have_http_status(:not_found)
    end

    it "gives 404 to a patient" do
      sign_in_as(patient)
      delete availability_slot_path(slot)

      expect(response).to have_http_status(:not_found)
    end
  end
end
