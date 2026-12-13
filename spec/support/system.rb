# System specs (spec/system): a real headless Chrome through Selenium, as Rails' own system tests do
# (ActionDispatch::SystemTestCase). Only for what needs a browser: JavaScript (Stimulus controllers), focus, caret.
#
# Chrome is started before each example, so a Chrome that cannot start is seen here, not in the middle of a spec:
# - on CI (GitHub Actions sets CI=true) that is an error, and the spec FAILS: CI is the gate for these specs;
# - anywhere else (a machine without Chrome's libraries, such as the owner's WSL) the spec is pending, with the
#   reason printed. To run them there once: sudo apt-get install -y libnss3 libasound2t64 libxcomposite1
#   libxdamage1 libxrandr2 (Selenium Manager downloads Chrome for Testing and chromedriver by itself).
# Find buttons and fields by their aria-label too, as a screen reader does: an icon-only button (the show/hide
# password button) has no other name. Off by default in Capybara.
Capybara.enable_aria_label = true

RSpec.configure do |config|
  config.before(type: :system) do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 800 ]
  end

  config.before(type: :system) do
    page.driver.browser # starts Chrome now
  rescue Selenium::WebDriver::Error::WebDriverError => e
    raise if ENV["CI"].present?

    skip "Chrome could not start on this machine (#{e.class}: #{e.message.lines.first&.strip}). CI runs this spec."
  end
end

# Capybara 3.40.0 (the latest) resets Chrome after each example with the CDP command Storage.clearDataForOrigin and
# origin "*". Chrome 158 refuses "*" ("invalid argument: * is not a valid URL"), so every system spec ended in an
# error after its expectations had passed (first CI run of PR #73). The same reset, with what Chrome still accepts:
# all cookies, then the storage of the app's own origin (the only site these specs open).
# Remove this when a Capybara release sends a valid origin.
module ChromeResetWithAValidOrigin
  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    origin = Capybara.current_session.server&.base_url
    super(cmd, params.merge(origin: origin)) if origin
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithAValidOrigin)
