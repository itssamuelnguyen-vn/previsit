require "rails_helper"

# "My appointments": GET /appointments (upcoming, then past and cancelled) and PATCH /appointments/:id/cancel.
# The cancel rules themselves are tested in spec/models/appointment_spec.rb (#cancel!).
RSpec.describe "My appointments", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
  end

  def html = Nokogiri::HTML(response.body)
  def texts(css) = html.css(css).map { |node| node.dup.tap { |copy| copy.css("[aria-hidden]").remove }.text.squish }

  def at(day, hour, min = 0) = Time.zone.local(2026, 12, day, hour, min)

  let(:patient) { create(:user, password: "fixture-pass-123") }
  let(:lan) { create(:doctor_profile, display_name: "Lan Pham (demo)", specialty: "general_practice").user }

  def appointment_at(starts_at, *traits, patient: self.patient)
    create(:appointment, *traits, patient: patient, availability_slot: create(:availability_slot, doctor: lan, starts_at: starts_at))
  end

  # A visit that has already happened: its slot is created while it is still in the future (BR-011).
  # Parentheses matter: in `travel_to at(7, 9) { ... }` the block would go to `at`, not to `travel_to`.
  let!(:past) do
    travel_to(at(7, 9)) { appointment_at(at(8, 8)) }
  end

  # Tuesday 8 Dec 2026, 10:00 in Vietnam.
  before { travel_to at(8, 10) }

  let!(:soon) { appointment_at(at(8, 11)) }               # in 1 hour: too late to cancel (BR-030)
  let!(:tomorrow) { appointment_at(at(9, 9, 30)) }        # can be cancelled
  let!(:cancelled) { appointment_at(at(11, 10), :cancelled) }
  let!(:someone_elses) { appointment_at(at(10, 9), patient: create(:user)) }

  describe "GET /appointments" do
    it "sends a signed-out visitor to sign in" do
      get appointments_path

      expect(response).to redirect_to(new_session_path)
    end

    it "does not let a doctor in" do
      sign_in_as(create(:user, :doctor, password: "fixture-pass-123"))
      get appointments_path

      expect(response).to redirect_to(root_path)
    end

    context "when a patient opens it" do
      before { sign_in_as(patient) }

      it "BR-003: lists only the patient's upcoming appointments, soonest first", :aggregate_failures do
        get appointments_path

        upcoming = texts("#upcoming-appointments > li")
        expect(upcoming.size).to eq(2)
        expect(upcoming[0]).to include("11:00 · Dr. Lan Pham (demo)", "General practice")
        expect(upcoming[1]).to include("09:30 · Dr. Lan Pham (demo)")
        expect(response.body).not_to include("09:00 · Dr.") # someone else's appointment
      end

      it "BR-030: offers Cancel 2 hours or more before the visit, and the clinic's phone advice otherwise",
         :aggregate_failures do
        get appointments_path

        soon_item, tomorrow_item = html.css("#upcoming-appointments > li")
        expect(soon_item.at_css("form")).to be_nil
        expect(soon_item.text).to include("It is too late to cancel online. Please call the clinic: 028 0000 0000.")
        expect(soon_item.at_css('a[href="tel:+842800000000"]').text).to eq("028 0000 0000")

        form = tomorrow_item.at_css("form")
        expect(form["action"]).to eq(cancel_appointment_path(tomorrow))
        expect(form.at_css('input[name="_method"]')["value"]).to eq("patch")
        expect(form["data-turbo-confirm"]).to eq("Cancel your appointment on Wed 9 Dec, 09:30?")
        # Every button says "Cancel"; the label says which appointment, like the slot delete button.
        expect(form.at_css("button, input[type=submit]")["aria-label"]).to eq("Cancel the appointment on Wed 9 Dec, 09:30")
      end

      # The form's state next to each upcoming appointment (mock: "Form needed" / "Form sent").
      it "shows the form's state: to fill in, sent, or deadline passed", :aggregate_failures do
        create(:intake_form, appointment: tomorrow)
        later = appointment_at(at(10, 14))
        travel_to at(8, 10, 55) # 5 minutes before "soon": too late to send its form (BR-043)
        get appointments_path

        items = html.css("#upcoming-appointments > li")
        soon_item = items.find { it.text.include?("11:00") }
        tomorrow_item = items.find { it.text.include?("09:30") }
        later_item = items.find { it.text.include?("14:00") }
        expect(soon_item.text).to include("Form deadline passed")
        expect(soon_item.at_css(".badge")["class"]).not_to include("urgent") # neutral, not red
        expect(tomorrow_item.text).to include("Form sent")
        expect(tomorrow_item.at_css("a[href='#{appointment_intake_form_path(tomorrow)}']").text).to eq("View form")
        expect(later_item.text).to include("Form needed")
        expect(later_item.at_css("a[href='#{new_appointment_intake_form_path(later)}']").text).to eq("Fill in the form")
      end

      # PR B: when the form is still needed, say by when (BR-043: 10 minutes before the visit).
      it "shows the form deadline next to \"Form needed\", in Vietnamese too", :aggregate_failures do
        get appointments_path
        item = html.css("#upcoming-appointments > li").find { it.text.include?("09:30") }
        expect(item.text.squish).to include("Form needed", "Deadline: 09:20")

        get appointments_path(locale: :vi)
        item = html.css("#upcoming-appointments > li").find { it.text.include?("09:30") }
        expect(item.text.squish).to include("Cần điền phiếu", "Hạn gửi: 09:20")
      end

      # PR B: Cancel is a secondary button on its own row, so it does not compete with "Fill in the form".
      it "shows Cancel as a secondary button on its own row", :aggregate_failures do
        get appointments_path
        item = html.css("#upcoming-appointments > li").find { it.text.include?("09:30") }
        button = item.at_css(".cancel-row form button, .cancel-row form input[type=submit]")

        expect(button["class"]).to include("btn-secondary")
        expect(button["class"]).not_to include("btn-danger")
        expect(button.text.squish.presence || button["value"]).to eq("Cancel")
      end

      it "folds past and cancelled appointments below, newest first", :aggregate_failures do
        get appointments_path

        folded = html.at_css("details#past-appointments")
        expect(folded["open"]).to be_nil
        items = folded.css("li").map { |item| item.text.squish }
        expect(items.size).to eq(2)
        expect(items[0]).to include("10:00 · Dr. Lan Pham (demo)", "Cancelled on 8 Dec", "Cancelled")
        expect(items[1]).to include("08:00 · Dr. Lan Pham (demo)", "Past")
      end

      it "shows an empty state with a booking link when nothing is upcoming", :aggregate_failures do
        [ soon, tomorrow ].each { |appointment| appointment.update_columns(status: "cancelled", cancelled_at: Time.current) }
        get appointments_path

        empty = html.at_css(".empty-state")
        expect(empty.text.squish).to include("No upcoming appointments", "Book a 30-minute visit with one of our doctors.")
        expect(empty.at_css("a[href='#{book_path}']")).to be_present
      end

      it "marks \"My appointments\" as the current page in the header, not \"Book a visit\"", :aggregate_failures do
        get appointments_path

        expect(html.css(%(header a[href="#{appointments_path}"][aria-current="page"])).size).to eq(2)
        expect(html.css(%(header a[href="#{book_path}"][aria-current])).size).to eq(0)
      end

      it "runs the same number of queries with more appointments (no N+1)" do
        def queries_for_page
          count = 0
          counter = ->(*, payload) { count += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get appointments_path }
          count
        end

        before_more = queries_for_page
        other_doctor = create(:doctor_profile, specialty: "pediatrics").user
        with_form = create(:appointment, patient: patient, availability_slot: create(:availability_slot, doctor: other_doctor, starts_at: at(12, 9)))
        create(:intake_form, appointment: with_form)
        appointment_at(at(13, 9), :cancelled)

        expect(queries_for_page).to eq(before_more)
      end

      it "is in Vietnamese under /vi", :aggregate_failures do
        get appointments_path(locale: :vi)

        expect(html.at_css("h1").text).to eq("Lịch hẹn của tôi")
        expect(html.at_css("#upcoming-appointments").text).to include("BS. Lan Pham (demo)", "Đa khoa",
                                                                      "Đã quá giờ huỷ lịch trực tuyến. Vui lòng gọi cho phòng khám: 028 0000 0000.")
      end
    end
  end

  describe "PATCH /appointments/:id/cancel" do
    it "sends a signed-out visitor to sign in" do
      patch cancel_appointment_path(tomorrow)

      expect(response).to redirect_to(new_session_path)
    end

    context "when a patient cancels" do
      before { sign_in_as(patient) }

      it "BR-024: cancels the appointment, keeps it, and says which one", :aggregate_failures do
        expect { patch cancel_appointment_path(tomorrow) }.not_to change(Appointment, :count)

        expect(tomorrow.reload).to be_cancelled
        expect(response).to redirect_to(appointments_path)
        follow_redirect!
        expect(html.at_css("#flash-notice").text).to eq("Your appointment on Wed 9 Dec, 09:30 is cancelled.")
      end

      it "BR-030: refuses a visit that starts in less than 2 hours, with the clinic's phone advice", :aggregate_failures do
        patch cancel_appointment_path(soon)

        expect(soon.reload).to be_booked
        follow_redirect!
        expect(html.at_css("#flash-alert").text).to eq("It is too late to cancel online. Please call the clinic: 028 0000 0000.")
      end

      it "BR-003: gives 404 for another patient's appointment and leaves it booked", :aggregate_failures do
        patch cancel_appointment_path(someone_elses)

        expect(response).to have_http_status(:not_found)
        expect(someone_elses.reload).to be_booked
      end

      it "says an appointment was already cancelled, instead of cancelling it again", :aggregate_failures do
        patch cancel_appointment_path(tomorrow)
        first = tomorrow.reload.cancelled_at
        travel 1.minute
        patch cancel_appointment_path(tomorrow) # a second tab, or a double click

        expect(tomorrow.reload.cancelled_at).to eq(first)
        follow_redirect!
        expect(html.at_css("#flash-alert").text).to eq("This appointment was already cancelled.")
        expect(html.at_css("#flash-notice")).to be_nil
      end

      it "says it in Vietnamese under /vi" do
        tomorrow.cancel!
        patch cancel_appointment_path(tomorrow, locale: :vi)
        follow_redirect!

        expect(html.at_css("#flash-alert").text).to eq("Lịch hẹn này đã được huỷ trước đó.")
      end

      it "gives the Cancel button a label with the date and time in Vietnamese" do
        get appointments_path(locale: :vi)

        expect(html.css("#upcoming-appointments form button, #upcoming-appointments form input[type=submit]").map { it["aria-label"] })
          .to eq([ "Huỷ lịch hẹn lúc Thứ 4 9/12, 09:30" ])
      end

      it "BR-031: puts the slot back on the booking page" do
        patch cancel_appointment_path(tomorrow)
        get book_path(doctor: lan.id, day: "2026-12-09")

        expect(html.css("#booking-times a").map(&:text)).to include("09:30")
      end
    end

    it "gives 404 to a doctor and leaves the appointment booked", :aggregate_failures do
      sign_in_as(create(:user, :doctor, password: "fixture-pass-123"))
      patch cancel_appointment_path(tomorrow)

      expect(response).to have_http_status(:not_found)
      expect(tomorrow.reload).to be_booked
    end
  end
end
