require "rails_helper"

# M10: a show/hide button on every password field (password_toggle_controller.js). A real browser, because the
# behavior is JavaScript, focus and caret. The markup of every field is in spec/requests/password_fields_spec.rb.
RSpec.describe "Show password", type: :system do
  let(:field) { find_field("Password") }
  let(:button) { find_button("Show password") }

  def active_element_id = page.evaluate_script("document.activeElement.id")
  def caret = page.evaluate_script("[document.activeElement.selectionStart, document.activeElement.selectionEnd]")

  before { visit new_session_path(locale: :en) }

  describe "the toggle button" do
    it "shows the password and hides it again, with a fixed label and aria-pressed", :aggregate_failures do
      field.fill_in(with: "fixture-pass-123")

      button.click
      expect(field[:type]).to eq("text")
      expect(button["aria-pressed"]).to eq("true")
      expect(button["aria-label"]).to eq("Show password") # the label never changes (advisor, 2026-12-13)
      expect(field.value).to eq("fixture-pass-123")

      button.click
      expect(field[:type]).to eq("password")
      expect(button["aria-pressed"]).to eq("false")
    end

    # CSS picks the icon from aria-pressed: an <svg> has no `hidden` property, so JavaScript could not (advisor).
    it "shows the open eye while hidden and the crossed-out eye while shown", :aggregate_failures do
      expect(button).to have_css("svg[data-icon='show']", visible: :visible)
      expect(button).to have_css("svg[data-icon='hide']", visible: :hidden)

      button.click
      expect(button).to have_css("svg[data-icon='hide']", visible: :visible)
      expect(button).to have_css("svg[data-icon='show']", visible: :hidden)

      button.click
      expect(button).to have_css("svg[data-icon='show']", visible: :visible)
      expect(button).to have_css("svg[data-icon='hide']", visible: :hidden)
    end

    it "keeps the focus in the field and the caret where it was, when clicked while typing", :aggregate_failures do
      field.fill_in(with: "fixture-pass-123")
      page.execute_script("document.getElementById('password').setSelectionRange(3, 3)")

      button.click

      expect(active_element_id).to eq("password")
      expect(caret).to eq([ 3, 3 ])
    end

    it "works from the keyboard, and the focus stays on the button", :aggregate_failures do
      field.fill_in(with: "fixture-pass-123")
      button.send_keys(:space)

      expect(field[:type]).to eq("text")
      expect(button["aria-pressed"]).to eq("true")
      expect(page.evaluate_script("document.activeElement.getAttribute('aria-controls')")).to eq("password")
    end

    it "has its label in Vietnamese under /vi" do
      visit new_session_path(locale: :vi)

      expect(page).to have_button("Hiện mật khẩu")
    end
  end

  describe "sending the form" do
    it "signs in with the password shown" do
      create(:user, email_address: "an.nguyen@example.com", password: "fixture-pass-123")
      fill_in "Email", with: "an.nguyen@example.com"
      field.fill_in(with: "fixture-pass-123")
      button.click

      click_button "Sign in"

      expect(page).to have_css("details.account-menu") # the patient's account menu (M11)
    end

    # A password manager offers to save what was in a type="password" field. A listener added after the controller's
    # runs after it, records the type, and stops the sending so the page stays to be read.
    it "turns the field back to type password before the form is sent" do
      fill_in "Email", with: "an.nguyen@example.com" # required: an empty field stops the sending before submit
      field.fill_in(with: "fixture-pass-123")
      button.click
      page.execute_script(<<~JS)
        document.querySelector("form").addEventListener("submit", (event) => {
          window.typeAtSubmit = document.getElementById("password").type
          event.preventDefault()
        })
      JS

      click_button "Sign in"

      expect(page.evaluate_script("window.typeAtSubmit")).to eq("password")
    end
  end

  describe "every password field of sign up" do
    it "has its own button, with its own name, each one showing only its own field", :aggregate_failures do
      visit new_registration_path(locale: :en)
      password, confirmation = find_field("Password"), find_field("Repeat password")

      find_button("Show password confirmation").click
      expect(confirmation[:type]).to eq("text")
      expect(password[:type]).to eq("password")

      find_button("Show password", exact: true).click
      expect(password[:type]).to eq("text")
    end
  end
end
