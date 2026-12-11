require "rails_helper"

RSpec.describe "Home", type: :request do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: "fixture-pass-123" }
  end

  describe "the note for a signed-in user" do
    it "tells a doctor about the work schedule, not about booking", :aggregate_failures do
      sign_in_as(create(:user, :doctor, password: "fixture-pass-123"))
      get root_path(locale: :vi)

      expect(response.body).to include("Bạn đã đăng nhập. Hãy thêm các khung giờ bạn có thể khám vào lịch làm việc.")
      expect(Nokogiri::HTML(response.body).at_css("main a[href='/vi/schedule']").text).to eq("Mở lịch làm việc")
      expect(response.body).not_to include("đặt lịch hẹn.")
    end

    it "invites a patient to book, with a button to the booking page", :aggregate_failures do
      sign_in_as(create(:user, password: "fixture-pass-123"))
      get root_path

      expect(response.body).to include("You&#39;re signed in. Choose a doctor and a free time to book a visit.")
      expect(Nokogiri::HTML(response.body).at_css("main a[href='/en/book']").text).to eq("Book a visit")
    end
  end

  describe "the sample appointment card" do
    it "adds the doctor title from the locale", :aggregate_failures do
      get root_path
      expect(response.body).to include("Dr. Lan Pham (demo)")

      get root_path(locale: :vi)
      expect(response.body).to include("BS. Lan Pham (demo)")
    end

    it "names the specialty with the same translation as the booking page", :aggregate_failures do
      get root_path
      expect(response.body).to include("General practice · 30 minutes")

      get root_path(locale: :vi)
      expect(response.body).to include("Đa khoa · 30 phút")
    end

    it "dates the sample tomorrow in Ho Chi Minh City, so it is never in the past", :aggregate_failures do
      travel_to(Time.utc(2026, 12, 11, 17, 30)) do # already 00:30 on 12 December in Asia/Ho_Chi_Minh
        get root_path
        expect(response.body).to include("Tomorrow, Sunday 13 December")

        get root_path(locale: :vi)
        expect(response.body).to include("Ngày mai, Chủ nhật, 13/12")
      end
    end
  end
end
