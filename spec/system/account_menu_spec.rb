require "rails_helper"

# M11: the patient's account menu in the header (<details> + disclosure_controller.js). A real browser, because the
# behavior is JavaScript, focus and layout. The markup is in spec/requests/layout_spec.rb.
RSpec.describe "Account menu", type: :system do
  # TEST FIXTURE ONLY — not a real secret
  before do
    create(:user, email_address: "an.nguyen@example.com", password: "fixture-pass-123")
    visit new_session_path(locale: :en)
    fill_in "Email", with: "an.nguyen@example.com"
    fill_in "Password", with: "fixture-pass-123"
    click_button "Sign in"
    expect(page).to have_css("details.account-menu") # signed in
  end

  let(:menu) { find("details.account-menu") }
  let(:summary) { find("details.account-menu > summary") }

  def menu_open? = page.evaluate_script("document.querySelector('details.account-menu').open")
  def active_element_is_summary? = page.evaluate_script(
    "document.activeElement === document.querySelector('details.account-menu > summary')"
  )

  it "opens on a click and shows the full email and Sign out", :aggregate_failures do
    expect(page).to have_no_text("an.nguyen@example.com")

    # Capybara's :button selector does not include <summary>: find it by its accessible name.
    find("summary[aria-label='Account menu: an.nguyen@example.com']").click

    within(menu) do
      expect(page).to have_text("an.nguyen@example.com")
      expect(page).to have_button("Sign out")
    end
  end

  it "closes on Esc and puts the focus back on the button", :aggregate_failures do
    summary.click
    menu.find_button("Sign out").send_keys(:escape)

    expect(menu_open?).to be(false)
    expect(active_element_is_summary?).to be(true)
  end

  it "closes on a click outside it" do
    summary.click
    find("footer p", text: "PreVisit is a portfolio demo").click # plain text, nothing to follow

    expect(menu_open?).to be(false)
  end

  it "stays open on a click inside it" do
    summary.click
    menu.find("p", text: "an.nguyen@example.com").click

    expect(menu_open?).to be(true)
  end

  it "signs out from the menu" do
    summary.click
    menu.click_button("Sign out")

    expect(page).to have_link("Sign in")
  end

  it "shows a visible focus ring on the button when reached with the keyboard", :aggregate_failures do
    find_link("My appointments").send_keys(:tab)

    expect(active_element_is_summary?).to be(true)
    expect(page.evaluate_script("getComputedStyle(document.activeElement).outlineStyle")).to eq("solid")
  end

  it "has its name in Vietnamese under /vi" do
    visit root_path(locale: :vi)

    expect(page).to have_css("summary[aria-label='Menu tài khoản: an.nguyen@example.com']")
  end

  # The narrowest desktop layout (sm, 640px and up, shows the desktop header; 768px is a small tablet): the card
  # opens under the button, its right edge on the button's, fully inside the window, above the page's content.
  it "opens inside the window at 768px, its right edge on the button's", :aggregate_failures do
    page.current_window.resize_to(768, 800)
    summary.click

    box = ->(selector) { page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().toJSON()") }
    button = box.call("details.account-menu > summary")
    card = box.call("details.account-menu > div")
    width = page.evaluate_script("document.documentElement.clientWidth")

    expect(card["right"]).to be_within(1).of(button["right"])
    expect(card["left"]).to be >= 0
    expect(card["right"]).to be <= width
    expect(card["top"]).to be >= button["bottom"]
    expect(page.evaluate_script("getComputedStyle(document.querySelector('details.account-menu > div')).zIndex").to_i)
      .to be >= 40
  end
end
