require "rails_helper"

# The doctor's Schedule page: GET /schedule (a week), POST /schedule (one slot), DELETE /schedule/:id.
RSpec.describe "Availability slots (Schedule page)", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "password123" }
  end

  def html = Nokogiri::HTML(response.body)

  # Tuesday 8 Dec 2026, 10:00 in Vietnam. The current week is Mon 7 – Sun 13 Dec.
  before { travel_to Time.zone.local(2026, 12, 8, 10, 0) }

  let(:doctor) { create(:user, :doctor, password: "password123") }
  let(:other_doctor) { create(:user, :doctor) }
  let(:patient) { create(:user, password: "password123") }

  def at(day, hour, min = 0) = Time.zone.local(2026, 12, day, hour, min)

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

      before do
        # Each of these must stay off the page.
        create(:availability_slot, :deleted, doctor: doctor, starts_at: at(11, 14))
        create(:availability_slot, doctor: other_doctor, starts_at: at(9, 15))
        create(:availability_slot, doctor: doctor, starts_at: at(15, 8)) # next week
        sign_in_as(doctor)
      end

      it "shows only this doctor's active slots of the current week", :aggregate_failures do
        get availability_slots_path

        expect(response).to have_http_status(:ok)
        week = html.at_css("#week-grid").text
        expect(week).to include("09:30")
        expect(week).not_to include("14:00", "15:00", "08:00")
      end

      it "has a row only for times that have a slot that week" do
        create(:availability_slot, doctor: doctor, starts_at: at(12, 9, 30))
        get availability_slots_path

        expect(html.css("#week-grid [data-row-time]").map { it["data-row-time"] }).to eq([ "09:30" ])
      end

      it "lets the doctor delete a future slot but not a past one", :aggregate_failures do
        travel_to at(10, 9, 30) # the slot starts now, so it is past
        create(:availability_slot, doctor: doctor, starts_at: at(10, 11))
        get availability_slots_path

        delete_forms = html.css("#week-grid form[action]").map { it["action"] }
        expect(delete_forms).to eq([ availability_slot_path(AvailabilitySlot.find_by!(starts_at: at(10, 11)), locale: :en) ])
      end

      # Owner's requirement for booking PR 3: a booked slot says so and has no delete button. The server still refuses
      # the delete (BR-013, see DELETE below); hiding the button only keeps the doctor from trying.
      it "BR-013: shows a booked slot as \"Booked\" with no delete button, in the grid and the phone list",
         :aggregate_failures do
        booked = create(:availability_slot, doctor: doctor, starts_at: at(11, 9, 30))
        create(:appointment, availability_slot: booked)
        get availability_slots_path

        %w[#week-grid #week-list].each do |view|
          forms = html.css("#{view} form[action]").map { it["action"] }
          expect(forms).to eq([ availability_slot_path(free, locale: :en) ])
          expect(html.at_css(view).text).to include("Booked", "Free")
        end
      end

      # v0.2 PR 3: a booked slot opens the doctor's appointment page, past ones too.
      it "links a booked slot to its appointment page, in the grid and the phone list, past ones too", :aggregate_failures do
        booked = create(:appointment, availability_slot: create(:availability_slot, doctor: doctor, starts_at: at(8, 11)))
        travel_to at(8, 12) # the visit is over
        get availability_slots_path

        %w[#week-grid #week-list].each do |view|
          expect(html.css("#{view} a[href='#{schedule_appointment_path(booked, locale: :en)}']").size).to eq(1)
        end
      end

      # US-11: the state of each booked appointment's form and summary.
      describe "US-11: the summary state of a booked slot" do
        let(:appointment) { create(:appointment, availability_slot: create(:availability_slot, doctor: doctor, starts_at: at(11, 9))) }

        def link_in(view) = html.at_css("#{view} a[href='#{schedule_appointment_path(appointment, locale: :en)}']")

        it "says it in the phone list, and in the grid link's aria-label", :aggregate_failures do
          create(:visit_summary, :ready, intake_form: create(:intake_form, appointment: appointment))
          get availability_slots_path

          expect(link_in("#week-list").text.squish).to include("Summary ready")
          expect(link_in("#week-grid")["aria-label"]).to include("Summary ready")
        end

        # 1) A form sent before the AI summary existed has none: not "pending".
        it "says \"No summary\" for a sent form without a summary", :aggregate_failures do
          create(:intake_form, appointment: appointment)
          get availability_slots_path

          expect(link_in("#week-list").text.squish).to include("No summary")
          expect(link_in("#week-list").text.squish).not_to include("Summary pending")
        end

        it "says when there is no form yet" do
          appointment
          get availability_slots_path

          expect(link_in("#week-list").text.squish).to include("No form")
        end

        it "marks possible urgent symptoms with a red dot in the grid, and in words for a screen reader", :aggregate_failures do
          create(:visit_summary, intake_form: create(:intake_form, appointment: appointment, main_symptom: "Chest pain"))
          get availability_slots_path

          expect(link_in("#week-grid").at_css(".urgent-dot")).to be_present
          expect(link_in("#week-grid")["aria-label"]).to include("possible urgent symptoms")
          expect(link_in("#week-list").text.squish).to include("possible urgent symptoms")
        end

        it "has no red dot without red flags" do
          create(:visit_summary, intake_form: create(:intake_form, appointment: appointment))
          get availability_slots_path

          expect(link_in("#week-grid").at_css(".urgent-dot")).to be_nil
        end
      end

      it "shows \"Free\" again when the appointment was cancelled (BR-031)" do
        cancelled = create(:availability_slot, doctor: doctor, starts_at: at(11, 9, 30))
        create(:appointment, :cancelled, availability_slot: cancelled)
        get availability_slots_path

        expect(html.css("#week-grid form[action]").size).to eq(2)
      end

      it "says \"Đã đặt\" in Vietnamese" do
        create(:appointment, availability_slot: free)
        get availability_slots_path(locale: :vi)

        expect(html.at_css("#week-grid").text).to include("Đã đặt")
      end

      # ScheduleWeek gets the slots and their booked state up front; a query per slot would make this fail.
      it "runs the same number of queries with more booked slots (no N+1)" do
        def queries_for_page
          count = 0
          counter = ->(*, payload) { count += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get availability_slots_path }
          count
        end

        create(:visit_summary, intake_form: create(:intake_form, appointment: create(:appointment, availability_slot: free)))
        before_more = queries_for_page
        [ 10, 11, 12 ].each do |hour|
          booked = create(:appointment, availability_slot: create(:availability_slot, doctor: doctor, starts_at: at(11, hour)))
          create(:visit_summary, :ready, intake_form: create(:intake_form, appointment: booked)) # c) forms and summaries too
        end

        expect(queries_for_page).to eq(before_more)
      end

      it "marks today in the week grid and in the phone list", :aggregate_failures do
        get availability_slots_path

        expect(html.css("#week-grid [aria-current='date']").map(&:text).join).to include("Tue")
        expect(html.at_css("#week-list [aria-current='date']").text).to include("Tuesday 8 December")
      end

      it "offers \"This week\" only when another week is shown", :aggregate_failures do
        get availability_slots_path
        expect(html.css("nav a").map(&:text)).not_to include("This week")

        get availability_slots_path(week: "2026-12-21")
        this_week = html.css("nav a").find { it.text == "This week" }
        expect(this_week["href"]).to eq(availability_slots_path(locale: :en))
      end

      it "shows another week from ?week=, starting on its Monday" do
        get availability_slots_path(week: "2026-12-16")

        expect(html.at_css("#week-grid").text).to include("08:00")
      end

      it "falls back to the current week when ?week= is not a date" do
        get availability_slots_path(week: "not-a-date")

        expect(html.at_css("#week-grid").text).to include("09:30")
      end

      it "shows an empty state for a week with no slots", :aggregate_failures do
        get availability_slots_path(week: "2026-12-21")

        expect(html.at_css("#week-grid")).to be_nil
        expect(html.at_css(".empty-state").text).to include("No time slots in this week")
      end

      it "is in Vietnamese under /vi" do
        get availability_slots_path(locale: :vi)

        expect(html.at_css("h1").text).to eq("Lịch làm việc")
      end

      describe "the add-a-slot form" do
        def form_day = html.at_css("#availability_slot_day")["value"]
        def form_start_time = html.at_css("#availability_slot_start_time option[selected]").text

        it "starts at tomorrow 09:00, because today's 09:00 has often passed", :aggregate_failures do
          get availability_slots_path

          expect(form_day).to eq("2026-12-09")
          expect(form_start_time).to eq("09:00")
        end

        it "starts at the Monday of a later week that is open" do
          get availability_slots_path(week: "2026-12-21")

          expect(form_day).to eq("2026-12-21")
        end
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

  describe "POST /schedule" do
    def add_slot(day:, start_time:, **extra)
      post availability_slots_path, params: { availability_slot: { day: day, start_time: start_time, **extra } }
    end

    context "when signed in as a doctor" do
      before { sign_in_as(doctor) }

      it "creates the slot at that time in Vietnam and shows its week", :aggregate_failures do
        expect { add_slot(day: "2026-12-16", start_time: "09:30") }.to change(AvailabilitySlot, :count).by(1)

        expect(AvailabilitySlot.last).to have_attributes(doctor: doctor, starts_at: at(16, 9, 30))
        expect(response).to redirect_to(availability_slots_path(week: "2026-12-14"))
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to include("Time slot added.")
      end

      it "keeps the day and moves the start time to the next half hour, for the next slot", :aggregate_failures do
        add_slot(day: "2026-12-16", start_time: "09:30")
        follow_redirect!

        expect(html.at_css("#availability_slot_day")["value"]).to eq("2026-12-16")
        expect(html.at_css("#availability_slot_start_time option[selected]").text).to eq("10:00")
      end

      it "keeps 23:30 after a slot at 23:30, the last start of the day" do
        add_slot(day: "2026-12-16", start_time: "23:30")
        follow_redirect!

        expect(html.at_css("#availability_slot_start_time option[selected]").text).to eq("23:30")
      end

      it "BR-011: always creates the slot for the signed-in doctor, whatever doctor_id is sent" do
        add_slot(day: "2026-12-16", start_time: "09:30", doctor_id: other_doctor.id)

        expect(AvailabilitySlot.last.doctor).to eq(doctor)
      end

      it "BR-012: shows the overlap as a form error, not a 500", :aggregate_failures do
        create(:availability_slot, doctor: doctor, starts_at: at(16, 9, 30))

        expect { add_slot(day: "2026-12-16", start_time: "09:30") }.not_to change(AvailabilitySlot, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at_css("#availability_slot_starts_at_error").text)
          .to eq("You already have a time slot at this time.")
      end

      it "BR-011: rejects a time that has passed with a form error", :aggregate_failures do
        add_slot(day: "2026-12-08", start_time: "09:00")

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at_css("#availability_slot_starts_at_error").text)
          .to eq("This time has already passed. Please choose a later time.")
      end

      it "BR-010: rejects a start off the grid sent by hand, with a form error" do
        add_slot(day: "2026-12-16", start_time: "09:15")

        expect(html.at_css("#availability_slot_starts_at_error").text)
          .to eq("A time slot starts on the hour or half hour, for example 09:00 or 09:30.")
      end

      it "treats a day that does not exist as a missing time, not a 500", :aggregate_failures do
        add_slot(day: "2026-02-30", start_time: "09:00")

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at_css("#availability_slot_starts_at_error").text).to eq("Please choose a start time.")
      end
    end

    it "does not let a patient create a slot" do
      sign_in_as(patient)

      expect { add_slot(day: "2026-12-16", start_time: "09:30") }.not_to change(AvailabilitySlot, :count)
    end
  end

  describe "DELETE /schedule/:id" do
    let!(:slot) { create(:availability_slot, doctor: doctor, starts_at: at(16, 9, 30)) }

    it "BR-013: soft deletes the doctor's own slot and shows its week", :aggregate_failures do
      sign_in_as(doctor)
      delete availability_slot_path(slot)

      expect(slot.reload).to be_deleted
      expect(response).to redirect_to(availability_slots_path(week: "2026-12-14"))
      follow_redirect!
      expect(html.at_css("#flash-notice").text).to include("Time slot deleted.")
    end

    it "BR-013: refuses to delete a booked slot and says why", :aggregate_failures do
      create(:appointment, availability_slot: slot)
      sign_in_as(doctor)
      delete availability_slot_path(slot)

      expect(slot.reload).not_to be_deleted
      expect(response).to redirect_to(availability_slots_path(week: "2026-12-14"))
      follow_redirect!
      expect(html.at_css("#flash-alert").text).to include("This time slot is booked, so it cannot be deleted.")
    end

    it "BR-013: gives 404 for another doctor's slot and leaves it alone", :aggregate_failures do
      sign_in_as(other_doctor.tap { it.update!(password: "password123") })
      delete availability_slot_path(slot)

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
