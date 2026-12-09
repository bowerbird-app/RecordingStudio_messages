# frozen_string_literal: true

require "test_helper"
require "application_system_test_case"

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
