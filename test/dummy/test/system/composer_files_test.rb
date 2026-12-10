# frozen_string_literal: true

require "test_helper"
require "application_system_test_case"
require "base64"
require "zlib"

class ComposerFilesTest < ApplicationSystemTestCase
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

  test "previews picked files, drops one, and sends the rest" do
    kept = write_png("kept-#{@token}.png")
    dropped = write_png("dropped-#{@token}.png")
    notes = write_text("notes-#{@token}.txt")

    visit staff_message_center_path(group_id: @group.id)

    within(composer_form) do
      attach_file("message[files][]", [kept, dropped, notes], make_visible: true)
      assert_selector "img[alt='#{File.basename(kept)}']"
      assert_selector "img[alt='#{File.basename(dropped)}']"
      assert_text File.basename(notes)

      find("img[alt='#{File.basename(dropped)}']")
        .ancestor("[data-pending-file]")
        .find("button[aria-label='Remove']")
        .click

      assert_no_selector "img[alt='#{File.basename(dropped)}']"
      assert_selector "img[alt='#{File.basename(kept)}']"
      assert_text File.basename(notes)
    end

    find("#{composer_form} button[type=submit]").click

    assert_selector "[data-flat-pack-chat-record] img[alt='kept-#{@token}']"
    assert_text "notes-#{@token}.txt"
    assert_no_text "dropped-#{@token}"
  end

  test "pending images are square thumbnails and sent images stay large" do
    red = write_color_png("red-#{@token}.png", [220, 48, 48])
    blue = write_color_png("blue-#{@token}.png", [36, 86, 196])
    notes = write_text("notes-#{@token}.txt")

    visit staff_message_center_path(group_id: @group.id)

    within(composer_form) do
      attach_file("message[files][]", [red, blue, notes], make_visible: true)
      assert_selector "img[alt='#{File.basename(red)}']"
      assert_selector "img[alt='#{File.basename(blue)}']"
      assert_text File.basename(notes)
    end

    red_box = thumbnail_box(File.basename(red))
    blue_box = thumbnail_box(File.basename(blue))
    assert_in_delta 64, red_box["width"], 2
    assert_in_delta 64, red_box["height"], 2
    assert_in_delta 64, blue_box["width"], 2
    assert_in_delta 64, blue_box["height"], 2
    assert red_box["removeInside"], "remove control should sit on the thumbnail"
    assert_in_delta red_box["top"], blue_box["top"], 2
    assert_in_delta red_box["top"], chip_top(File.basename(notes)), 24
    capture_shot("composer-pending-thumbnails.png", composer_form)

    within(composer_form) do
      fill_in "message[body]", with: "Thumbnails #{@token}"
    end
    find("#{composer_form} button[type=submit]").click

    assert_text "Thumbnails #{@token}"
    scroll_to(find("[data-flat-pack-chat-record] img[alt='red-#{@token}']", visible: :all))
    assert_selector "[data-flat-pack-chat-record] img[alt='red-#{@token}']"
    scroll_to(find("[data-flat-pack-chat-record] img[alt='blue-#{@token}']", visible: :all))
    assert_selector "[data-flat-pack-chat-record] img[alt='blue-#{@token}']"
    assert_text "notes-#{@token}.txt"
    assert_operator sent_image_width("red-#{@token}"), :>, 64
    assert_no_selector "#{composer_form} img[alt='#{File.basename(red)}']"
    capture_sent_shot("composer-sent-attachments.png", [ "red-#{@token}", "blue-#{@token}" ])
  end

  test "upload opens the file picker before and after a send" do
    visit staff_message_center_path(group_id: @group.id)

    assert_upload_opens_file_chooser

    within(composer_form) do
      fill_in "message[body]", with: "Still here #{@token}"
    end
    find("#{composer_form} button[type=submit]").click
    assert_text "Still here #{@token}"

    assert_upload_opens_file_chooser
  end

  private

  def composer_form
    "form#conversation-#{@group.id}-composer"
  end

  def assert_upload_opens_file_chooser
    browser = page.driver.browser
    browser.execute_cdp("Page.enable")
    browser.execute_cdp("Page.setInterceptFileChooserDialog", enabled: true)
    browser.logs.get(:performance)

    find("button[aria-label='Add a file']").click
    find("label[for$='-files']", text: "Upload files or images").click

    opened = false
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    until opened || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      opened = browser.logs.get(:performance).any? { |entry| entry.message.include?("fileChooserOpened") }
      sleep 0.05 unless opened
    end

    assert opened, "Upload did not open the file picker"
  end

  def thumbnail_box(alt)
    page.evaluate_script(<<~JS)
      (() => {
        const image = document.querySelector("#{composer_form} img[alt='#{alt}']")
        const thumb = image.closest("[data-pending-file]")
        const button = thumb.querySelector("button")
        const imageBox = image.getBoundingClientRect()
        const buttonBox = button.getBoundingClientRect()
        const centerX = buttonBox.x + buttonBox.width / 2
        const centerY = buttonBox.y + buttonBox.height / 2
        return {
          width: imageBox.width,
          height: imageBox.height,
          top: imageBox.top,
          removeInside: centerX >= imageBox.left && centerX <= imageBox.right && centerY >= imageBox.top && centerY <= imageBox.bottom
        }
      })()
    JS
  end

  def chip_top(filename)
    page.evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector("#{composer_form} [data-recording-studio-messages--composer-target='files']")
        const chip = Array.from(row.children).find((node) => node.textContent.includes("#{filename}"))
        return chip.getBoundingClientRect().top
      })()
    JS
  end

  def sent_image_width(alt)
    page.evaluate_script(<<~JS)
      (() => {
        const image = document.querySelector("[data-flat-pack-chat-record] img[alt='#{alt}']")
        return image.getBoundingClientRect().width
      })()
    JS
  end

  def capture_shot(filename, selector)
    page.driver.browser.execute_cdp(
      "Emulation.setDeviceMetricsOverride",
      width: 1400,
      height: 900,
      deviceScaleFactor: 2,
      mobile: false
    )
    box = page.evaluate_script(<<~JS)
      (() => {
        const node = document.querySelector("#{selector}")
        node.scrollIntoView({ block: "center" })
        const rect = node.getBoundingClientRect()
        return { x: rect.x, y: rect.y, width: rect.width, height: rect.height }
      })()
    JS
    write_clip(filename, box)
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  def write_clip(filename, box)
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
    File.binwrite(Rails.root.join("tmp/#{filename}"), Base64.decode64(shot["data"]))
  end

  def capture_sent_shot(filename, alts)
    page.driver.browser.execute_cdp(
      "Emulation.setDeviceMetricsOverride",
      width: 1400,
      height: 900,
      deviceScaleFactor: 2,
      mobile: false
    )
    box = page.evaluate_script(<<~JS, alts)
      ((alts) => {
        const images = alts.map((alt) => document.querySelector(`[data-flat-pack-chat-record] img[alt='${alt}']`))
        const form = document.querySelector("#{composer_form}")
        let scroller = images[0].parentElement
        while (scroller && scroller.scrollHeight <= scroller.clientHeight + 1) scroller = scroller.parentElement
        if (scroller) {
          const delta = images[0].getBoundingClientRect().bottom - (scroller.getBoundingClientRect().top + scroller.clientHeight) + 24
          scroller.style.scrollBehavior = "auto"
          if (delta > 0) scroller.scrollTop += delta
        }
        const boxes = images.map((image) => image.getBoundingClientRect())
        const formBox = form.getBoundingClientRect()
        const left = Math.min(...boxes.map((item) => item.left), formBox.left) - 16
        const top = Math.min(...boxes.map((item) => item.top)) - 120
        const right = Math.max(...boxes.map((item) => item.right), formBox.right) + 16
        const bottom = Math.max(...boxes.map((item) => item.bottom), formBox.bottom) + 12
        return { x: left, y: top, width: right - left, height: bottom - top }
      })(arguments[0])
    JS
    write_clip(filename, box)
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  def write_color_png(filename, color, width: 240, height: 160)
    row = (+"\x00").b
    row << color.pack("C*") * width
    raw = row * height
    ihdr = [width, height, 8, 2, 0, 0, 0].pack("N2C5")
    png = (+"\x89PNG\r\n\x1a\n").b
    png << png_chunk("IHDR", ihdr)
    png << png_chunk("IDAT", Zlib::Deflate.deflate(raw))
    png << png_chunk("IEND", "")
    path = Rails.root.join("tmp", filename)
    File.binwrite(path, png)
    path.to_s
  end

  def png_chunk(type, data)
    [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N")
  end

  def write_png(filename)
    path = Rails.root.join("tmp", filename)
    File.binwrite(path, Base64.decode64(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    ))
    path.to_s
  end

  def write_text(filename)
    path = Rails.root.join("tmp", filename)
    File.write(path, "A note for the composer.")
    path.to_s
  end
end
