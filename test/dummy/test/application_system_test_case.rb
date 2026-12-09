# frozen_string_literal: true

require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [1400, 900] do |options|
    options.add_argument("--no-sandbox")
    options.add_argument("--disable-dev-shm-usage")
    options.add_argument("--disable-gpu")
    options.logging_prefs = { performance: "ALL" }
    options.add_chromium_option("perfLoggingPrefs", { "enablePage" => true })
  end
end

# Capybara 3.40 ends a Chrome reset with Storage.clearDataForOrigin origin "*".
# Chrome 158 rejects that origin. This is the fallback merged in
# teamcapybara/capybara#2868, which is not in a release yet.
module ChromeResetWithoutWildcardOrigin
  private

  def execute_cdp(cmd, params = {})
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)
