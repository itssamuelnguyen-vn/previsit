require "rails_helper"

# The patient's booking page: GET /book (doctor, day, time) and POST /appointments (book the chosen slot).
# The booking rules themselves are tested in spec/models/appointment_spec.rb and booking_race_spec.rb.
RSpec.describe "Appointments (booking page)", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
  end

  def html = Nokogiri::HTML(response.body)
  # The text a screen reader reads: aria-hidden parts (the avatar initials) are left out.
  def texts(css) = html.css(css).map { |node| node.dup.tap { |copy| copy.css("[aria-hidden]").remove }.text.squish }

  # Tuesday 8 Dec 2026, 10:00 in Vietnam.
  before { travel_to Time.zone.local(2026, 12, 8, 10, 0) }

  def at(day, hour, min = 0) = Time.zone.local(2026, 12, day, hour, min)

  def doctor_named(name, specialty)
    create(:doctor_profile, display_name: name, specialty: specialty).user
  end

  let(:patient) { create(:user, password: "fixture-pass-123") }
  let(:lan) { doctor_named("Lan Pham (demo)", "general_practice") }
  let(:minh) { doctor_named("Minh Tran (demo)", "pediatrics") }
  let!(:hoa) { doctor_named("Hoa Vo (demo)", "dermatology") } # no slots

  let!(:lan_nine) { create(:availability_slot, doctor: lan, starts_at: at(9, 9)) }
  let!(:lan_nine_thirty) { create(:availability_slot, doctor: lan, starts_at: at(9, 9, 30)) }

  before do
    create(:availability_slot, doctor: lan, starts_at: at(10, 14))
    create(:appointment, availability_slot: create(:availability_slot, doctor: lan, starts_at: at(9, 10))) # booked
    create(:availability_slot, :deleted, doctor: lan, starts_at: at(9, 11))
    create(:availability_slot, doctor: lan, starts_at: at(8, 10, 30)) # starts in 30 minutes (BR-021)
    create(:availability_slot, doctor: minh, starts_at: at(11, 8))
  end

  describe "GET /book" do
    it "sends a signed-out visitor to sign in" do
      get book_path

      expect(response).to redirect_to(new_session_path)
    end

    it "does not let a doctor in", :aggregate_failures do
      sign_in_as(create(:user, :doctor, password: "fixture-pass-123"))
      get book_path

      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(html.at_css("#flash-alert").text).to include("You don't have permission to do that.")
    end

    # The redesigned booking page (owner's plan, PR B): doctors, a week of days, times by morning and afternoon, and
    # "Your appointment". Tuesday 8 Dec 2026 10:00: Lan has Wed 9 (09:00, 09:30) and Thu 10 (14:00); Minh has Fri 11
    # (08:00); Hoa has nothing.
    context "when a patient opens it" do
      before { sign_in_as(patient) }

      def chosen(css) = texts("#{css} [aria-current='true']")

      it "lists the doctors with free times and their next one; the others in one box at the end", :aggregate_failures do
        get book_path

        expect(texts("#booking-doctors a")).to eq([
          "Dr. Lan Pham (demo) General practice Next: Wednesday 9 December · 09:00",
          "Dr. Minh Tran (demo) Pediatrics Next: Friday 11 December · 08:00"
        ])
        expect(html.at_css("#booking-doctors-none").text.squish).to include("No free times in the next 30 days", "Dr. Hoa Vo (demo)")
      end

      it "starts with the first doctor who has free times, the week of their next one and its first open day",
         :aggregate_failures do
        get book_path

        expect(chosen("#booking-doctors").first).to start_with("Dr. Lan Pham (demo)")
        expect(texts("#booking-days a, #booking-days [aria-disabled='true']").size).to eq(7)
        expect(chosen("#booking-days")).to eq([ "Wed 9 Dec" ])
      end

      it "shows every day of the week, but only days with a free time are links", :aggregate_failures do
        get book_path

        expect(texts("#booking-days a")).to eq([ "Wed 9 Dec", "Thu 10 Dec" ])
        expect(html.css("#booking-days [aria-disabled='true']").size).to eq(5)
      end

      it "groups the day's free times into morning and afternoon: not booked, not deleted, not in less than 1 hour",
         :aggregate_failures do
        get book_path
        expect(texts("#booking-times-morning a")).to eq([ "09:00", "09:30" ])
        expect(html.at_css("#booking-times-afternoon")).to be_nil

        get book_path(doctor: lan.id, day: "2026-12-10")
        expect(texts("#booking-times-afternoon a")).to eq([ "14:00" ])
      end

      it "moves between weeks, never before this week", :aggregate_failures do
        get book_path(doctor: minh.id)
        expect(html.at_css("#booking-week-previous")["aria-disabled"]).to eq("true")

        get book_path(doctor: minh.id, week: "2026-12-14")
        expect(texts("#booking-days a")).to eq([])
        expect(html.at_css("a#booking-week-previous")["href"]).to include("week=2026-12-07")
      end

      it "keeps Confirm disabled until a time is chosen", :aggregate_failures do
        get book_path
        expect(html.at_css("#booking-confirm button[type=submit], #booking-confirm input[type=submit]")["disabled"]).not_to be_nil # a boolean attribute: present, even when empty
        expect(html.at_css("#booking-confirm").text).to include("Choose a time to book it.")

        get book_path(doctor: lan.id, day: "2026-12-09", slot: lan_nine_thirty.id)
        confirm = html.at_css("#booking-confirm")
        expect(confirm.text.squish).to include("Wednesday 9 December · 09:30–10:00", "Dr. Lan Pham (demo)",
                                               "fill in the form before the visit")
        expect(confirm.at_css("form")["action"]).to eq(appointments_path)
        expect(confirm.at_css("form")["data-turbo-frame"]).to eq("_top") # booking leaves the frame
        expect(confirm.at_css('input[name="appointment[availability_slot_id]"]')["value"]).to eq(lan_nine_thirty.id.to_s)
        expect(confirm.at_css("button[type=submit], input[type=submit]")["disabled"]).to be_nil
      end

      describe "BR-021 / BR-030: a time that can be booked but not cancelled online" do
        let!(:in_ninety_minutes) { create(:availability_slot, doctor: lan, starts_at: at(8, 11, 30)) }
        let!(:in_two_hours) { create(:availability_slot, doctor: lan, starts_at: at(8, 12)) }

        def notice = html.at_css("#booking-confirm #cancel-notice")

        it "says so before Confirm when the time is less than 2 hours away, tied to the button", :aggregate_failures do
          get book_path(doctor: lan.id, day: "2026-12-08", slot: in_ninety_minutes.id)

          expect(notice.text).to eq("This visit is less than 2 hours away, so it cannot be cancelled online.")
          expect(html.at_css("#booking-confirm input[type=submit]")["aria-describedby"]).to eq("cancel-notice")
          # Before Confirm: the notice comes first in the page (an XPath union keeps document order).
          expect(html.xpath("//*[@id='booking-confirm']//*[@id='cancel-notice' or self::form]").map(&:name)).to eq(%w[p form])
        end

        it "says it in Vietnamese under /vi" do
          get book_path(locale: :vi, doctor: lan.id, day: "2026-12-08", slot: in_ninety_minutes.id)

          expect(notice.text).to eq("Lịch khám này còn chưa đến 2 tiếng nữa, nên không thể huỷ trực tuyến.")
        end

        it "says nothing from exactly 2 hours away, the first time that can be cancelled online", :aggregate_failures do
          [ in_two_hours, lan_nine_thirty ].each do |slot|
            get book_path(doctor: lan.id, day: slot.starts_at.to_date.iso8601, slot: slot.id)
            expect(html.at_css("#booking-confirm form")).to be_present
            expect(notice).to be_nil
            expect(html.at_css("#booking-confirm input[type=submit]")["aria-describedby"]).to be_nil
          end
        end
      end

      it "says how many more appointments the patient can book (BR-022)" do
        get book_path

        expect(html.at_css("#booking-remaining").text.squish).to eq("You can book 3 more appointments.")
      end

      it "at 3 upcoming appointments: says so at the top and offers no time (BR-022)", :aggregate_failures do
        [ at(12, 9), at(12, 10), at(12, 11) ].each do |time|
          create(:appointment, patient: patient, availability_slot: create(:availability_slot, starts_at: time))
        end
        get book_path(doctor: lan.id, day: "2026-12-09", slot: lan_nine_thirty.id)

        expect(html.at_css("#booking-limit").text).to include("You already have 3 upcoming appointments")
        expect(html.at_css("#booking-limit a[href='#{appointments_path(locale: :en)}']").text).to eq("My appointments")
        expect(html.css("#booking-times a")).to be_empty
        expect(html.at_css("#booking-confirm button[type=submit], #booking-confirm input[type=submit]")["disabled"]).not_to be_nil # a boolean attribute: present, even when empty
      end

      # Advisor's review: the doctors and the days are lists to choose from, not site navigation. The section around
      # each one already names it; a <nav> with the same name was a second, duplicate landmark.
      it "shows the doctors and the days as lists, not as navigation landmarks", :aggregate_failures do
        get book_path

        expect(html.css("turbo-frame#booking nav")).to be_empty
        expect(html.css("ul#booking-doctors > li").size).to eq(2)
        expect(html.css("ul#booking-days > li").size).to eq(7)
      end

      it "loads its choices in a Turbo Frame that updates the URL" do
        get book_path

        expect(html.at_css("turbo-frame#booking")["data-turbo-action"]).to eq("advance")
      end

      it "says when the chosen doctor has no free times" do
        get book_path(doctor: hoa.id)

        expect(html.at_css(".empty-state").text.squish).to include("Dr. Hoa Vo (demo) has no free times in this week.")
      end

      it "ignores a doctor, day or time that does not fit, instead of failing", :aggregate_failures do
        get book_path(doctor: "abc", week: "nope", day: "2026-02-31", slot: "999999")

        expect(response).to have_http_status(:ok)
        expect(chosen("#booking-doctors").first).to start_with("Dr. Lan Pham (demo)")
        expect(html.at_css("#booking-confirm form input[name='appointment[availability_slot_id]']")).to be_nil
      end

      it "does not offer a booked slot as the chosen time" do
        get book_path(doctor: lan.id, day: "2026-12-09", slot: Appointment.first.availability_slot_id)

        expect(html.at_css("#booking-confirm input[name='appointment[availability_slot_id]']")).to be_nil
      end

      # BookingPage loads everything up front; a query per doctor in the view (N+1) would make this fail.
      it "runs the same number of queries with more doctors (no N+1)" do
        def queries_for_page
          count = 0
          counter = ->(*, payload) { count += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get book_path }
          count
        end

        before_more = queries_for_page
        3.times { |i| create(:availability_slot, doctor: doctor_named("Extra #{i}", "pediatrics"), starts_at: at(12, 9)) }

        expect(queries_for_page).to eq(before_more)
      end

      it "is in Vietnamese under /vi, specialties included", :aggregate_failures do
        get book_path(locale: :vi)

        expect(html.at_css("h1").text).to eq("Đặt lịch khám")
        expect(html.at_css(".page-sub").text).to eq("Mỗi lần khám 30 phút. Giờ theo TP. Hồ Chí Minh.")
        expect(texts("#booking-doctors a").first).to eq("BS. Lan Pham (demo) Đa khoa Gần nhất: Thứ tư, 9/12 · 09:00")
        expect(html.at_css("#booking-remaining").text.squish).to eq("Bạn có thể đặt thêm 3 lịch hẹn.")
      end

      # On a phone the doctor's name wraps; a cut name ("Lan Pham (de…") would hide which doctor it is.
      it "lets a long doctor name wrap instead of cutting it" do
        get book_path

        expect(html.css("#booking-doctors a b").map { |name| name["class"].to_s.split }.flatten).not_to include("truncate")
      end
    end
  end

  describe "POST /appointments" do
    def book(slot, **extra) = post appointments_path, params: { appointment: { availability_slot_id: slot.id, **extra } }

    it "sends a signed-out visitor to sign in" do
      book(lan_nine)

      expect(response).to redirect_to(new_session_path)
    end

    context "when a patient books" do
      before { sign_in_as(patient) }

      it "books the slot for the signed-in patient and shows it in \"My appointments\"", :aggregate_failures do
        expect { book(lan_nine_thirty) }.to change(Appointment, :count).by(1)

        expect(Appointment.last).to have_attributes(patient: patient, availability_slot: lan_nine_thirty, status: "booked")
        expect(response).to redirect_to(appointments_path)
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to eq("Your appointment is booked: Wed 9 Dec, 09:30 with Dr. Lan Pham (demo).")
      end

      it "BR-003: books for the signed-in patient, whatever patient_id is sent" do
        other_patient = create(:user)
        book(lan_nine, patient_id: other_patient.id)

        expect(Appointment.last.patient).to eq(patient)
      end

      it "BR-020: sends the patient back to the page with the BR-020 message when someone booked it first",
         :aggregate_failures do
        create(:appointment, availability_slot: lan_nine)

        expect { book(lan_nine) }.not_to change(Appointment, :count)
        expect(response).to redirect_to(book_path(doctor: lan.id, day: "2026-12-09"))
        follow_redirect!
        expect(html.at_css("#flash-alert").text)
          .to eq("This time slot was just booked by someone else. Please choose another time.")
      end

      it "BR-021: refuses a slot that starts in less than 1 hour, with the reason", :aggregate_failures do
        too_soon = AvailabilitySlot.find_by!(starts_at: at(8, 10, 30))

        expect { book(too_soon) }.not_to change(Appointment, :count)
        follow_redirect!
        expect(html.at_css("#flash-alert").text)
          .to eq("You can book a time only if it starts in 1 hour or more. Please choose a later time.")
      end

      it "gives the reason in Vietnamese under /vi" do
        create(:appointment, availability_slot: lan_nine)
        post appointments_path(locale: :vi), params: { appointment: { availability_slot_id: lan_nine.id } }
        follow_redirect!

        expect(html.at_css("#flash-alert").text).to eq("Khung giờ này vừa có người khác đặt. Bạn hãy chọn giờ khác.")
      end
    end

    it "does not let a doctor book", :aggregate_failures do
      sign_in_as(create(:user, :doctor, password: "fixture-pass-123"))

      expect { book(lan_nine) }.not_to change(Appointment, :count)
      expect(response).to redirect_to(root_path)
    end
  end
end
