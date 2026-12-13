# System specs (spec/system): a real headless Chrome through Selenium, as Rails' own system tests do
# (ActionDispatch::SystemTestCase). Only for what needs a browser: JavaScript (Stimulus controllers), focus, caret.
#
# Chrome is started before each example, so a Chrome that cannot start is seen here, not in the middle of a spec:
# - on CI (GitHub Actions sets CI=true) that is an error, and the spec FAILS: CI is the gate for these specs;
# - anywhere else (a machine without Chrome's libraries, such as the owner's WSL) the spec is pending, with the
#   reason printed. To run them there once: sudo apt-get install -y libnss3 libasound2t64 libxcomposite1
#   libxdamage1 libxrandr2 (Selenium Manager downloads Chrome for Testing and chromedriver by itself).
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
