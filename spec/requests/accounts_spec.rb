require "rails_helper"

# BR-065 (M12): the patient's Account page, /:locale/account. The header (M11) is in spec/requests/layout_spec.rb.
RSpec.describe "Account page", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
  end

  def page_html = Nokogiri::HTML(response.body)

  let(:patient) { create(:user, email_address: "an.nguyen@example.com") }

  describe "GET /account" do
    it "BR-065: shows a patient the email as read-only, the name field, Save and the nightly reset", :aggregate_failures do
      sign_in_as(patient)
      get account_path(locale: :en)

      expect(response).to have_http_status(:ok)
      expect(page_html.at_css("h1").text).to eq("Account")
      expect(page_html.at_css("main").text).to include("an.nguyen@example.com")
      expect(page_html.css("main input[name='user[email_address]']")).to be_empty # read-only: not a field
      # No maxlength: the browser counts UTF-16 units, so a name typed with combining accents would stop early, and a
      # pasted name would be cut without a word. The server says why instead.
      expect(page_html.at_css("input#user_display_name:not([maxlength])")).to be_present
      expect(page_html.at_css("main form input[type=submit]")["value"]).to eq("Save")
      expect(page_html.at_css("main").text)
        .to include("This is a demo: all data, including your account, is deleted every night at about 3:00 (Vietnam time).")
    end

    it "BR-065: is in Vietnamese under /vi" do
      sign_in_as(patient)
      get account_path(locale: :vi)

      expect(page_html.at_css("h1").text).to eq("Tài khoản")
    end

    it "BR-065: gives a doctor a 404" do
      sign_in_as(create(:user, :doctor))
      get account_path(locale: :en)

      expect(response).to have_http_status(:not_found)
    end

    it "BR-065: sends a signed-out visitor to sign in, then back to the Account page", :aggregate_failures do
      get account_path(locale: :en)
      expect(response).to redirect_to(new_session_path(locale: :en))

      sign_in_as(patient)
      expect(response).to redirect_to(account_url(locale: :en))
    end
  end

  describe "PATCH /account" do
    def save(name, locale: :en, **extra)
      patch account_path(locale: locale), params: { user: { display_name: name, **extra } }
    end

    before { sign_in_as(patient) }

    it "BR-065: saves a Vietnamese name with its accents and says so", :aggregate_failures do
      save("  Nguyễn Thị Ánh  ", locale: :vi)

      expect(response).to redirect_to(account_path(locale: :vi))
      expect(patient.reload.display_name).to eq("Nguyễn Thị Ánh")
      follow_redirect!
      expect(page_html.at_css("[role='status']").text.strip).to eq("Đã lưu tên hiển thị.")
    end

    # The advisor's finding on PR #75: "saved" was shown, but the name never reached the database (the dev server
    # still had the users columns from before the migration, so display_name was only an attribute in memory). Each
    # value is read back from the database, then shown by the header on a new request.
    {
      "  Nguyễn Thị Ánh  " => "Nguyễn Thị Ánh",
      "AnhTest" => "AnhTest",
      "Anh Test" => "Anh Test"
    }.each do |sent, stored|
      it "BR-065: stores #{sent.inspect} as #{stored.inspect} in the database, and the header shows it after a reload",
         :aggregate_failures do
        save(sent, locale: :vi)

        expect(User.find(patient.id).display_name).to eq(stored)
        expect(User.where(id: patient.id).pick(:display_name)).to eq(stored) # straight from the column, no model
        get account_path(locale: :vi)
        expect(page_html.at_css("details.account-menu > summary").text.squish).to eq("#{stored[0]} #{stored}")
        expect(page_html.at_css("input#user_display_name")["value"]).to eq(stored)
      end
    end

    it "BR-065: refuses 41 characters with the reason next to the field, and saves nothing", :aggregate_failures do
      save("a" * 41)

      expect(response).to have_http_status(:unprocessable_content)
      expect(patient.reload.display_name).to be_nil
      expect(page_html.at_css("p#user_display_name_error").text)
        .to eq("Your display name can have at most 40 characters.")
      expect(page_html.at_css("input#user_display_name[aria-invalid='true']")).to be_present
    end

    it "BR-065: clears the name when the field is sent empty" do
      patient.update!(display_name: "Ánh")
      save("")

      expect(patient.reload.display_name).to be_nil
    end

    it "BR-065: changes only the display name, never the email or the role", :aggregate_failures do
      save("Ánh", email_address: "other@example.com", role: "doctor")

      patient.reload
      expect(patient.display_name).to eq("Ánh")
      expect(patient.email_address).to eq("an.nguyen@example.com")
      expect(patient).to be_patient
    end

    it "BR-065: escapes the name everywhere it is shown", :aggregate_failures do
      save("<script>alert(1)</script>")
      follow_redirect!

      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
    end

    it "BR-065: gives a doctor a 404 and changes nothing", :aggregate_failures do
      delete session_path
      doctor = create(:user, :doctor)
      sign_in_as(doctor)
      save("Nick")

      expect(response).to have_http_status(:not_found)
      expect(doctor.reload.display_name).to be_nil
    end
  end

  describe "BR-065: shared demo accounts are read-only" do
    let(:demo) { create(:user, email_address: "patient1@example.com", display_name: "Ngọc Anh (demo)") }

    before do
      delete session_path
      sign_in_as(demo)
    end

    it "shows the name in a locked field, with no Save button and a sentence saying why", :aggregate_failures do
      get account_path(locale: :en)

      expect(page_html.at_css("input#user_display_name[disabled]")["value"]).to eq("Ngọc Anh (demo)")
      expect(page_html.css("main form button, main form input[type=submit]")).to be_empty
      expect(page_html.at_css("#display_name_locked").text)
        .to eq("This demo account is shared by every visitor, so its name cannot be changed. Sign up for your own account to try it.")
      expect(page_html.at_css("input#user_display_name")["aria-describedby"]).to eq("display_name_locked")
    end

    it "refuses a change sent anyway, and keeps the name", :aggregate_failures do
      patch account_path(locale: :en), params: { user: { display_name: "Rude name" } }

      expect(response).to redirect_to(root_path(locale: :en))
      expect(demo.reload.display_name).to eq("Ngọc Anh (demo)")
    end

    it "does not lock a patient who signed up with another @example.com address" do
      delete session_path
      sign_in_as(create(:user, email_address: "patient3@example.com"))
      get account_path(locale: :en)

      expect(page_html.at_css("input#user_display_name[disabled]")).to be_nil
    end
  end

  # The doctor identifies a patient by email, never by a nickname (BR-065).
  describe "BR-065: the doctor's pages" do
    it "show the patient's email, never the display name", :aggregate_failures do
      patient.update!(display_name: "Bé Na")
      doctor = create(:user, :doctor)
      create(:doctor_profile, user: doctor)
      slot = create(:availability_slot, doctor: doctor, starts_at: 2.days.from_now.change(hour: 9, min: 0))
      appointment = create(:appointment, availability_slot: slot, patient: patient)

      delete session_path
      sign_in_as(doctor)
      get schedule_appointment_path(appointment, locale: :en)

      expect(response.body).to include("an.nguyen@example.com")
      expect(response.body).not_to include("Bé Na")
    end
  end
end
