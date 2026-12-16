# frozen_string_literal: true

require "test_helper"
require "application_system_test_case"

class InboxWidgetFrameTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    Warden.test_mode!
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    login_as(@staff, scope: :user)
    @mount = DummyCatalog.inbox_mount_recording
  end

  teardown do
    Warden.test_reset!
  end

  test "the card title from a framed dashboard widget opens the messages page" do
    visit dummy_inbox_widget_path

    frame = find("turbo-frame#recording_studio_dashboard_home_press_center_messages")
    assert_no_text "See all"
    link = frame.find_link("Press center messages")
    assert_equal "_top", link["data-turbo-frame"]
    assert_equal recording_studio_messages.message_groups_path(mount_id: @mount.id), URI(link[:href]).request_uri

    link.click

    assert_current_path recording_studio_messages.message_groups_path(mount_id: @mount.id)
    assert_text "Site inbox"
    assert_no_text "Content missing"
  end
end
