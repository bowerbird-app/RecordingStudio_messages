# frozen_string_literal: true

require "test_helper"
require "application_system_test_case"
require "base64"
require "json"
require "zlib"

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
    assert_no_selector "[data-pending-message]"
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
    assert_no_selector "[data-pending-message]"
    assert_selector "[data-flat-pack-chat-record] img[alt='enter-#{@token}']"
    assert_equal 1, messages_with(@token)
  end

  test "a second enter while sending does not send twice" do
    visit staff_message_center_path(group_id: @group.id)
    hold_sends
    fill_body("Twice #{@token}")

    body_field.send_keys(:enter, :enter)

    assert_field "message[body]", with: ""
    assert_selector "[data-pending-message]", count: 1
    assert_text "Twice #{@token}"
    release_sends
    assert_no_selector "[data-pending-message]"
    assert_equal 1, messages_with(@token)
  end

  test "a blank enter does nothing" do
    visit staff_message_center_path(group_id: @group.id)
    before = RecordingStudioMessages.message_recordings(@group).count
    fill_body("   ")

    body_field.send_keys(:enter)

    assert_no_text RecordingStudioMessages::Copy.t("errors.write_or_attach")
    assert_no_selector "[data-pending-message]"
    assert_equal "   ", body_field.value
    assert_equal before, RecordingStudioMessages.message_recordings(@group).count
  end

  test "the field clears and Sending shows while the response is held" do
    visit staff_message_center_path(group_id: @group.id)
    hold_sends
    fill_body("Pending #{@token}")

    body_field.send_keys(:enter)

    assert_field "message[body]", with: ""
    assert_selector "[data-pending-message] .fp-spinner"
    assert_equal "Sending", pending_status
    assert_no_selector "[data-pending-message] .mt-2"
    pending = capture_bubble("[data-pending-message]", "/opt/cursor/artifacts/pending-text-bubble.png")

    release_sends
    assert_no_selector "[data-pending-message]"
    assert_text "Pending #{@token}"
    assert_text "Sent "
    sent = capture_bubble("#message-#{saved_message(@token).id}", "/opt/cursor/artifacts/sent-text-bubble.png")
    assert_matching_bubbles("text", pending, sent)
    place_side_by_side(
      "/opt/cursor/artifacts/pending-text-bubble.png",
      "/opt/cursor/artifacts/sent-text-bubble.png",
      "/opt/cursor/artifacts/pending-vs-sent-text.png"
    )
  end

  test "a quick second send goes out after the first" do
    visit staff_message_center_path(group_id: @group.id)
    hold_sends
    fill_body("First #{@token}")
    body_field.send_keys(:enter)
    assert_selector "[data-pending-body]", text: "First #{@token}"

    fill_body("Second #{@token}")
    body_field.send_keys(:enter)

    assert_equal ["First #{@token}", "Second #{@token}"], pending_bodies
    release_sends
    assert_no_selector "[data-pending-message]"
    assert_equal ["First #{@token}", "Second #{@token}"], saved_bodies
  end

  test "a failed send puts the texts back and stops the queue" do
    visit staff_message_center_path(group_id: @group.id)
    hold_sends
    fill_body("Keep #{@token}")
    body_field.send_keys(:enter)
    assert_selector "[data-pending-message]", text: "Keep #{@token}"

    fill_body("Queued #{@token}")
    body_field.send_keys(:enter)
    fill_body("Draft #{@token}")
    fail_sends

    assert_no_selector "[data-pending-message]"
    assert_equal "Keep #{@token}\n\nQueued #{@token}\n\nDraft #{@token}", body_field.value
    assert_equal 0, messages_with(@token)
  end

  test "a send with an image shows the thumbnail while it is pending" do
    image = write_png("bubble-#{@token}.png", width: 240, height: 160)
    visit staff_message_center_path(group_id: @group.id)
    hold_sends

    within(composer_form) do
      attach_file("message[files][]", image, make_visible: true)
      fill_in "message[body]", with: "Shot #{@token}"
    end
    body_field.send_keys(:enter)

    assert_field "message[body]", with: ""
    assert_selector "[data-pending-message] img[alt='bubble-#{@token}.png']"
    assert_no_selector "[data-pending-message] .whitespace-pre-line img"
    assert_equal "Sending", pending_status
    pending = capture_bubble("[data-pending-message]", "/opt/cursor/artifacts/pending-image-bubble.png")

    release_sends
    assert_no_selector "[data-pending-message]"
    record = saved_message(@token)
    scroll_to(find("#message-#{record.id}", visible: :all))
    assert_selector "#message-#{record.id} img[alt='bubble-#{@token}']"
    assert_equal 1, messages_with(@token)
    sent = capture_bubble("#message-#{record.id}", "/opt/cursor/artifacts/sent-image-bubble.png")
    assert_matching_bubbles("image", pending, sent)
    place_side_by_side(
      "/opt/cursor/artifacts/pending-image-bubble.png",
      "/opt/cursor/artifacts/sent-image-bubble.png",
      "/opt/cursor/artifacts/pending-vs-sent-image.png"
    )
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

  def hold_sends
    page.execute_script(<<~JS)
      window.__holdSends = "hold"
      const original = window.fetch
      window.fetch = function(...args) {
        const context = this
        return new Promise((resolve, reject) => {
          const wait = () => {
            if (window.__holdSends === "hold") {
              window.setTimeout(wait, 30)
            } else if (window.__holdSends === "fail") {
              reject(new TypeError("Failed to fetch"))
            } else {
              original.apply(context, args).then(resolve, reject)
            }
          }
          wait()
        })
      }
    JS
  end

  def release_sends
    page.execute_script("window.__holdSends = 'go'")
  end

  def fail_sends
    page.execute_script("window.__holdSends = 'fail'")
  end

  def pending_status
    find("[data-pending-message] [data-flat-pack-chat-group-status]").text.squish
  end

  def pending_bodies
    all("[data-pending-body]", minimum: 1).map { |node| node.text.squish }
  end

  def saved_bodies
    RecordingStudioMessages.message_recordings(@group).filter_map { |recording|
      body = recording.recordable.body.to_s
      body if body.include?(@token)
    }
  end

  def saved_message(token)
    RecordingStudioMessages.message_recordings(@group).find { |recording|
      recording.recordable.body.to_s.include?(token)
    }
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

  def capture_bubble(selector, path)
    page.driver.browser.execute_cdp(
      "Emulation.setDeviceMetricsOverride",
      width: 1400,
      height: 1600,
      deviceScaleFactor: 2,
      mobile: false
    )
    page.execute_script(<<~JS)
      document.querySelectorAll("button").forEach((button) => {
        if ((button.textContent || "").includes("Jump to latest")) button.style.visibility = "hidden"
      })
    JS
    box = page.evaluate_script(<<~JS)
      (() => {
        const freeze = document.createElement("style")
        freeze.textContent = "*, *::before, *::after { transition: none !important; }"
        document.head.append(freeze)
        const node = document.querySelector(#{selector.to_json})
        const text = node.querySelector(".whitespace-pre-line")
        const pill = text.parentElement
        const column = pill.parentElement
        const media = [...column.children].find((child) => child.classList.contains("mt-2"))
        let scroller = node.parentElement
        while (scroller && !["auto", "scroll"].includes(getComputedStyle(scroller).overflowY)) {
          scroller = scroller.parentElement
        }
        if (scroller) {
          scroller.style.paddingBottom = "220px"
          scroller.style.overflow = "visible"
          scroller.style.maxHeight = "none"
          scroller.style.height = "auto"
        }
        let pane = node
        while (pane) {
          pane.style.maskImage = "none"
          pane.style.webkitMaskImage = "none"
          if (pane !== document.body && pane !== document.documentElement) {
            const overflow = getComputedStyle(pane).overflowY
            if (overflow === "auto" || overflow === "scroll" || overflow === "hidden") {
              pane.style.overflow = "visible"
              pane.style.maxHeight = "none"
            }
          }
          pane = pane.parentElement
        }
        const composer = document.querySelector("form[id$='-composer']")
        if (composer) composer.style.visibility = "hidden"
        window.scrollTo(0, 0)
        ;(pill).scrollIntoView({ block: "start", inline: "nearest" })
        const pillRect = pill.getBoundingClientRect()
        const mediaRect = media ? media.getBoundingClientRect() : pillRect
        const img = node.querySelector("img")
        const imgRect = img ? img.getBoundingClientRect() : null
        const left = Math.min(pillRect.left, mediaRect.left)
        const right = Math.max(pillRect.right, mediaRect.right)
        const pad = 8
        return {
          x: Math.max(left - pad, 0),
          y: Math.max(pillRect.top - pad, 0),
          width: right - left + pad * 2,
          height: mediaRect.bottom - pillRect.top + pad * 2,
          bubble: mediaRect.bottom - pillRect.top,
          pill: pillRect.height,
          media: media ? mediaRect.height : 0,
          image: imgRect ? imgRect.height : 0
        }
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
    File.binwrite(path, Base64.decode64(shot["data"]))
    width = File.binread(path, 4, 16).unpack1("N")
    assert_in_delta box["width"] * 2, width, 2
    box
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  def assert_matching_bubbles(kind, pending, sent)
    assert_in_delta sent["pill"], pending["pill"], 1,
      "#{kind} pill pending #{pending["pill"]} sent #{sent["pill"]}"
    assert_in_delta sent["bubble"], pending["bubble"], 1,
      "#{kind} bubble pending #{pending["bubble"]} sent #{sent["bubble"]}"
    assert_in_delta sent["image"], pending["image"], 1,
      "#{kind} image pending #{pending["image"]} sent #{sent["image"]}"
    path = "/opt/cursor/artifacts/bubble-heights.json"
    saved = File.exist?(path) ? JSON.parse(File.read(path)) : {}
    saved[kind] = {
      "pending_pill" => pending["pill"],
      "sent_pill" => sent["pill"],
      "pending_bubble" => pending["bubble"],
      "sent_bubble" => sent["bubble"],
      "pending_image" => pending["image"],
      "sent_image" => sent["image"],
      "pending_media" => pending["media"],
      "sent_media" => sent["media"]
    }
    File.write(path, JSON.pretty_generate(saved))
  end

  def place_side_by_side(left, right, path)
    script = <<~PY
      import sys
      from PIL import Image
      pending = Image.open(sys.argv[1]).convert("RGB")
      sent = Image.open(sys.argv[2]).convert("RGB")
      gap = 48
      canvas = Image.new("RGB", (pending.width + gap + sent.width, max(pending.height, sent.height)), (255, 255, 255))
      canvas.paste(pending, (0, 0))
      canvas.paste(sent, (pending.width + gap, 0))
      canvas.save(sys.argv[3])
    PY
    success = system("python3", "-c", script, left, right, path)
    assert success, "side by side screenshot failed"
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

  def write_png(filename, width: 1, height: 1)
    path = Rails.root.join("tmp", filename)
    File.binwrite(path, solid_png(width, height))
    path.to_s
  end

  def solid_png(width, height)
    rows = Array.new(height) { +"\x00" << ("\xff\x66\x99".b * width) }
    compressed = Zlib::Deflate.deflate(rows.join)
    chunk = lambda { |type, data|
      [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N")
    }
    ihdr = [width, height, 8, 2, 0, 0, 0].pack("NNCCCCC")
    "\x89PNG\r\n\x1a\n".b + chunk.call("IHDR", ihdr) + chunk.call("IDAT", compressed) + chunk.call("IEND", +"")
  end
end
