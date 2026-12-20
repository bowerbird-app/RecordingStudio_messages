# frozen_string_literal: true

require "test_helper"
require "application_system_test_case"

class MessageCenterPickerModalTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    Warden.test_mode!
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    login_as(@staff, scope: :user)
  end

  teardown do
    Warden.test_reset!
  end

  test "clicking Messages opens the FlatPack modal and a plain GET stays the two-column page" do
    visit root_path

    modal_id = RecordingStudioMessages::MessageCenterHelper::MODAL_ID
    assert_selector "##{modal_id}.hidden", visible: :all
    find("a[data-message-center-picker]", visible: :all).click

    assert_selector "##{modal_id}:not(.hidden)"
    assert_selector "##{modal_id} a[data-message-center=my_messages]"
    assert_no_selector "##{modal_id} [data-message-centers-loading]"
    assert_current_path root_path

    visit recording_studio_messages.message_centers_path

    assert_selector "div.grid.md\\:grid-cols-2"
    assert_selector "div.grid.md\\:grid-cols-2 > .fp-grid__item", count: 2
    assert_selector "div.grid.md\\:grid-cols-2 > .fp-grid__item:first-child a[data-message-center=my_messages]"
    assert_no_selector "div.grid.md\\:grid-cols-2 > .fp-grid__item:nth-child(2) .fp-empty-state"
    assert_no_selector "[data-message-centers-pane]"
    assert_current_path recording_studio_messages.message_centers_path
  end

  test "a host picker page-nav item opens the modal when page nav is also registered" do
    visit dummy_host_picker_nav_path

    modal_id = RecordingStudioMessages::MessageCenterHelper::MODAL_ID
    assert_selector "##{modal_id}.hidden", visible: :all
    find("header .fp-button-group__overflow > button").click
    find("a.fp-menu-row[data-message-center-picker=true]", visible: :visible).click

    assert_selector "##{modal_id}:not(.hidden)"
    assert_selector "##{modal_id} a[data-message-center=my_messages]"
    assert_current_path dummy_host_picker_nav_path

    visit recording_studio_messages.message_centers_path

    assert_selector "div.grid.md\\:grid-cols-2"
    assert_current_path recording_studio_messages.message_centers_path
  end
end
