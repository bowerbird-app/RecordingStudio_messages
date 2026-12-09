# frozen_string_literal: true

require "test_helper"
require "application_system_test_case"
require "base64"

class ComposerEnterTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    Warden.test_mode!
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    login_as(@staff, scope: :user)
    @group = DummyCatalog.support_group_recording
    @token = SecureRandom.hex(4)
  end

  teardown do
    Warden.test_reset!
  end

  test "enter without files sends once and clears the field" do
    visit staff_message_center_path(group_id: @group.id)
    fill_body("Enter #{@token}")

    body_field.send_keys(:enter)

    assert_field "message[body]", with: ""
    assert_text "Enter #{@token}"
    assert_equal 1, messages_with(@token)
  end

  test "enter with a picked image sends once and clears the field" do
    image = write_png("enter-#{@token}.png")
    visit staff_message_center_path(group_id: @group.id)

    within(composer_form) do
      attach_file("message[files][]", image, make_visible: true)
      assert_selector "img[alt='#{File.basename(image)}']"
      fill_in "message[body]", with: "Picture #{@token}"
    end
    body_field.send_keys(:enter)

    assert_field "message[body]", with: ""
    assert_selector "[data-flat-pack-chat-record] img[alt='enter-#{@token}']"
    assert_equal 1, messages_with(@token)
  end

  test "a second enter while sending does not send twice" do
    visit staff_message_center_path(group_id: @group.id)
    hold_the_response
    fill_body("Twice #{@token}")

    body_field.send_keys(:enter, :enter)

    assert_field "message[body]", with: ""
    assert_text "Twice #{@token}"
    assert_equal 1, messages_with(@token)
  end

  test "a blank enter keeps the draft and shows the error" do
    visit staff_message_center_path(group_id: @group.id)
    before = RecordingStudioMessages.message_recordings(@group).count
    fill_body("   ")

    body_field.send_keys(:enter)

    assert_text RecordingStudioMessages::Copy.t("errors.write_or_attach")
    assert_equal "   ", body_field.value
    assert_equal before, RecordingStudioMessages.message_recordings(@group).count
  end

  test "a long draft scrolls with no scrollbar" do
    visit staff_message_center_path(group_id: @group.id)
    draft = Array.new(12) { |index| "Line #{index + 1} stays in the draft #{@token}" }.join("\n")
    fill_body(draft)
    page.execute_script(
      "arguments[0].dispatchEvent(new Event('input', { bubbles: true }))",
      body_field
    )

    metrics = scrollbar_metrics
    assert_includes body_field[:class], "fp-scrollbar-hidden"
    assert_equal "none", metrics["scrollbarWidth"]
    assert_equal "none", metrics["webkitDisplay"]
    assert_operator metrics["scrollHeight"], :>, metrics["clientHeight"]

    capture_composer_screenshot
    sharp = scrollbar_metrics
    assert_equal "none", sharp["scrollbarWidth"]
    assert_operator sharp["scrollHeight"], :>, sharp["clientHeight"]
  end

  private

  def fill_body(text)
    within(composer_form) do
      fill_in "message[body]", with: text
    end
  end

  def composer_form
    "form#conversation-#{@group.id}-composer"
  end

  def body_field
    find("#{composer_form} textarea[name='message[body]']")
  end

  def messages_with(token)
    RecordingStudioMessages.message_recordings(@group).count { |recording|
      recording.recordable.body.to_s.include?(token)
    }
  end

  def hold_the_response
    page.execute_script(<<~JS)
      const original = window.fetch
      window.fetch = function(...args) {
        const pending = original.apply(this, args)
        return new Promise((resolve, reject) => {
          setTimeout(() => pending.then(resolve, reject), 800)
        })
      }
    JS
  end

  def scrollbar_metrics
    page.evaluate_script(<<~JS)
      (() => {
        const field = document.querySelector("#{composer_form} textarea[name='message[body]']")
        const style = getComputedStyle(field)
        const bar = getComputedStyle(field, "::-webkit-scrollbar")
        return {
          scrollbarWidth: style.scrollbarWidth,
          webkitDisplay: bar.display,
          scrollHeight: field.scrollHeight,
          clientHeight: field.clientHeight
        }
      })()
    JS
  end

  def capture_composer_screenshot
    page.driver.browser.execute_cdp(
      "Emulation.setDeviceMetricsOverride",
      width: 1400,
      height: 900,
      deviceScaleFactor: 2,
      mobile: false
    )
    box = page.evaluate_script(<<~JS)
      (() => {
        const form = document.querySelector("#{composer_form}")
        form.scrollIntoView({ block: "center" })
        const rect = form.getBoundingClientRect()
        return { x: rect.x, y: rect.y, width: rect.width, height: rect.height }
      })()
    JS
    shot = page.driver.browser.execute_cdp(
      "Page.captureScreenshot",
      format: "png",
      captureBeyondViewport: true,
      clip: {
        x: box["x"],
        y: box["y"],
        width: box["width"],
        height: box["height"],
        scale: 1
      }
    )
    File.binwrite(Rails.root.join("tmp/composer-scrollbar.png"), Base64.decode64(shot["data"]))
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  def write_png(filename)
    path = Rails.root.join("tmp", filename)
    File.binwrite(path, Base64.decode64(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    ))
    path.to_s
  end
end
