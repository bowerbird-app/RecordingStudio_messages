# frozen_string_literal: true

require "test_helper"
require "application_system_test_case"

class ChromeResetWithoutWildcardOriginTest < ActiveSupport::TestCase
  class RecordingDriver
    attr_reader :calls

    def initialize(reject_wildcard: false)
      @calls = []
      @reject_wildcard = reject_wildcard
    end

    def execute_cdp(cmd, params = {})
      if @reject_wildcard && cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"
        raise Selenium::WebDriver::Error::InvalidArgumentError, "* is not a valid URL"
      end

      @calls << [cmd, params]
    end
  end

  test "an accepted wildcard origin is left alone" do
    driver = driver_for

    driver.send(:execute_cdp, "Storage.clearDataForOrigin", origin: "*", storageTypes: "cookies")

    assert_equal [["Storage.clearDataForOrigin", { origin: "*", storageTypes: "cookies" }]], driver.calls
  end

  test "a rejected wildcard origin clears cookies another way" do
    driver = driver_for(reject_wildcard: true)

    driver.send(:execute_cdp, "Storage.clearDataForOrigin", origin: "*", storageTypes: "cookies,local_storage")

    assert_equal [["Network.clearBrowserCookies", {}]], driver.calls
  end

  test "a rejected real origin still raises" do
    driver = RecordingDriver.new
    driver.singleton_class.prepend(ChromeResetWithoutWildcardOrigin)
    driver.define_singleton_method(:execute_cdp) do |_cmd, _params = {}|
      raise Selenium::WebDriver::Error::InvalidArgumentError, "bad origin"
    end

    assert_raises(Selenium::WebDriver::Error::InvalidArgumentError) do
      driver.send(:execute_cdp, "Storage.clearDataForOrigin", origin: "http://127.0.0.1:3000")
    end
  end

  private

  def driver_for(**options)
    driver = RecordingDriver.new(**options)
    driver.singleton_class.prepend(ChromeResetWithoutWildcardOrigin)
    driver
  end
end
