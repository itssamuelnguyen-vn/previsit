require "rails_helper"

# BR-065 (M12): a patient sets a display name on the Account page, and the header (M11) shows it. A real browser, so
# the whole path is seen as a visitor sees it: the menu link, the form, the flash, the new header.
RSpec.describe "Account page", type: :system do
  # TEST FIXTURE ONLY — not a real secret
  def sign_in(email)
    visit new_session_path(locale: :en)
    fill_in "Email", with: email
    fill_in "Password", with: "fixture-pass-123"
    click_button "Sign in"
    expect(page).to have_css("details.account-menu")
  end

  let(:summary) { find("details.account-menu > summary") }

  context "with a patient's own account" do
    before do
      create(:user, email_address: "an.nguyen@example.com")
      sign_in("an.nguyen@example.com")
    end

    it "opens from the account menu, saves a Vietnamese name, and the header shows it", :aggregate_failures do
      summary.click
      find("details.account-menu").click_link("Account")
      expect(page).to have_css("h1", text: "Account")

      fill_in "Display name", with: "Nguyễn Thị Ánh"
      click_button "Save"

      expect(page).to have_css("[role='status']", text: "Your display name is saved.")
      expect(summary).to have_text("Nguyễn Thị Ánh")
      expect(summary.find("[aria-hidden='true']", match: :first)).to have_text("N")
      expect(summary["aria-label"]).to eq("Account menu: Nguyễn Thị Ánh (an.nguyen@example.com)")
    end

    it "refuses 41 characters, says why next to the field, and the header keeps the old name", :aggregate_failures do
      visit account_path(locale: :en)
      fill_in "Display name", with: "a" * 41
      click_button "Save"

      expect(page).to have_css("#user_display_name_error", text: "Your display name can have at most 40 characters.")
      expect(find_field("Display name")["aria-invalid"]).to eq("true")
      expect(summary).to have_text("an.nguyen")
    end
  end

  context "with a shared demo account" do
    before do
      create(:user, email_address: "patient1@example.com", display_name: "Ngọc Anh (demo)")
      sign_in("patient1@example.com")
    end

    it "shows the name locked, says why, and has no Save button", :aggregate_failures do
      expect(summary).to have_text("Ngọc Anh (demo)")

      visit account_path(locale: :vi)

      expect(find_field("Tên hiển thị", disabled: true).value).to eq("Ngọc Anh (demo)")
      expect(page).to have_text("Tài khoản demo này dùng chung cho mọi khách, nên không đổi được tên.")
      expect(page).to have_no_button("Lưu")
    end
  end
end
