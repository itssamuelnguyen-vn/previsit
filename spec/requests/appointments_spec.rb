require "rails_helper"

# The patient's booking page: GET /book (doctor, day, time) and POST /appointments (book the chosen slot).
# The booking rules themselves are tested in spec/models/appointment_spec.rb and booking_race_spec.rb.
RSpec.describe "Appointments (booking page)", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "password123" }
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

  let(:patient) { create(:user, password: "password123") }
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
      sign_in_as(create(:user, :doctor, password: "password123"))
      get book_path

      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(html.at_css("#flash-alert").text).to include("You don't have permission to do that.")
    end

    context "when a patient opens it" do
      before { sign_in_as(patient) }

      it "lists every doctor with the number of free times", :aggregate_failures do
        get book_path

        expect(texts("#booking-doctors a")).to eq([
          "Dr. Hoa Vo (demo) Dermatology No free times",
          "Dr. Lan Pham (demo) General practice 3 times left",
          "Dr. Minh Tran (demo) Pediatrics 1 time left"
        ])
      end

      it "starts with the first doctor who has free times, and their first day", :aggregate_failures do
        get book_path

        expect(texts('#booking-doctors a[aria-current="true"]')).to eq([ "Dr. Lan Pham (demo) General practice 3 times left" ])
        expect(texts("#booking-days a")).to eq([ "Wed 9 Dec", "Thu 10 Dec" ])
        expect(texts('#booking-days a[aria-current="true"]')).to eq([ "Wed 9 Dec" ])
      end

      it "shows only the free times of that day: not booked, not deleted, not in less than 1 hour" do
        get book_path

        expect(texts("#booking-times a")).to eq([ "09:00", "09:30" ])
      end

      it "shows another doctor's days and times when one is chosen", :aggregate_failures do
        get book_path(doctor: minh.id)

        expect(texts("#booking-days a")).to eq([ "Fri 11 Dec" ])
        expect(texts("#booking-times a")).to eq([ "08:00" ])
      end

      it "asks for a time until one is chosen", :aggregate_failures do
        get book_path

        expect(html.at_css("#booking-confirm form")).to be_nil
        expect(html.at_css("#booking-confirm").text).to include("Choose a time to book it.")
      end

      it "shows the chosen time with a button that books it", :aggregate_failures do
        get book_path(doctor: lan.id, day: "2026-12-09", slot: lan_nine_thirty.id)

        confirm = html.at_css("#booking-confirm")
        expect(confirm.text.squish).to include("Wednesday 9 December · 09:30–10:00", "Dr. Lan Pham (demo) · General practice")
        expect(confirm.at_css("form")["action"]).to eq(appointments_path)
        expect(confirm.at_css('input[name="appointment[availability_slot_id]"]')["value"]).to eq(lan_nine_thirty.id.to_s)
        expect(confirm.at_css('input[type="submit"], button[type="submit"]')).to be_present
      end

      it "says when the chosen doctor has no free times" do
        get book_path(doctor: hoa.id)

        expect(html.at_css(".empty-state").text.squish)
          .to include("Dr. Hoa Vo (demo) has no free times in the next 30 days.", "Choose another doctor or check again later.")
      end

      it "ignores a doctor, day or time that does not fit, instead of failing", :aggregate_failures do
        get book_path(doctor: "abc", day: "2026-02-31", slot: "999999")

        expect(response).to have_http_status(:ok)
        expect(texts('#booking-doctors a[aria-current="true"]').first).to start_with("Dr. Lan Pham (demo)")
        expect(html.at_css("#booking-confirm form")).to be_nil
      end

      it "does not offer a booked slot as the chosen time" do
        get book_path(doctor: lan.id, day: "2026-12-09", slot: Appointment.first.availability_slot_id)

        expect(html.at_css("#booking-confirm form")).to be_nil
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
        expect(texts("#booking-doctors a")).to eq([
          "BS. Hoa Vo (demo) Da liễu Không còn giờ trống",
          "BS. Lan Pham (demo) Đa khoa Còn 3 khung giờ",
          "BS. Minh Tran (demo) Nhi khoa Còn 1 khung giờ"
        ])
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
      sign_in_as(create(:user, :doctor, password: "password123"))

      expect { book(lan_nine) }.not_to change(Appointment, :count)
      expect(response).to redirect_to(root_path)
    end
  end
end
