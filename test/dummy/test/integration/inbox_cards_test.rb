# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class InboxCardsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @reader = User.find_by!(email: "jules@example.com")
  end

  test "staff sees a mine card and a team card side by side" do
    sign_in @staff
    get dummy_inbox_cards_path

    assert_response :success
    assert_select "html[data-theme='rounded']"
    assert_select "[data-inbox-card=mine]", text: /My messages/
    assert_select "[data-inbox-card=mine]", text: /Studio help/
    assert_select "[data-inbox-card=mount]", text: /Team inbox/
    assert_select "[data-inbox-card=mount]", text: /Site inbox/
    assert_select "[data-inbox-card=mine] a[href=?]", recording_studio_messages.my_messages_path
    assert_select "[data-inbox-card=mount] a[href=?]",
                  recording_studio_messages.message_groups_path(mount_id: DummyCatalog.inbox_mount_recording.id)
    assert_select ".grid.md\\:grid-cols-2"
  end

  test "a person with only direct grants sees the mine card" do
    sign_in @reader
    get dummy_inbox_cards_path

    assert_response :success
    assert_select "[data-inbox-card=mine]", text: /Studio help/
    assert_select "[data-inbox-card=mount]", count: 0
    refute_includes response.body, "Team inbox"
    refute_includes response.body, "Did the press stills land?"
    refute_includes response.body, "Site inbox"
  end

  test "inbox card rows open the conversation as a full page" do
    sign_in @staff
    get dummy_inbox_cards_path

    assert_response :success
    mine = recording_studio_messages.my_message_path(DummyCatalog.support_group_recording)
    mount = recording_studio_messages.message_group_path(DummyCatalog.inbox_group_recording)

    assert_select "[data-inbox-card=mine] a[href=?][data-turbo-frame=_top]", mine do |links|
      assert_nil links.first["aria-current"]
    end
    assert_select "[data-inbox-card=mount] a[href=?][data-turbo-frame=_top]", mount do |links|
      assert_nil links.first["aria-current"]
    end
    assert_select "[data-inbox-card=mine] h2 a[href=?][data-turbo-frame=_top]",
                  recording_studio_messages.my_messages_path,
                  text: "My messages"
    assert_select "[data-inbox-card=mount] h2 a[href=?][data-turbo-frame=_top]",
                  recording_studio_messages.message_groups_path(mount_id: DummyCatalog.inbox_mount_recording.id),
                  text: "Team inbox"
    refute_select "[data-inbox-card] footer"
    refute_includes response.body, "See all"
    refute_select "[data-inbox-card] a[data-turbo-stream]"
    refute_select "[data-inbox-card] a[data-turbo-frame=?]", "messages-message-center-panel"

    get mine
    assert_response :success
    assert_includes response.body, "Studio help"

    get mount
    assert_response :success
    assert_includes response.body, "Site inbox"
  end

  test "the card title inside a dashboard widget frame targets the top" do
    sign_in @staff
    get dummy_inbox_widget_path

    assert_response :success
    frame = "recording_studio_dashboard_home_press_center_messages"
    href = recording_studio_messages.message_groups_path(mount_id: DummyCatalog.inbox_mount_recording.id)
    row = recording_studio_messages.message_group_path(DummyCatalog.inbox_group_recording)

    assert_select "turbo-frame##{frame}" do
      assert_select "h2 a[href=?][data-turbo-frame=_top]", href, text: "Press center messages"
      assert_select "a[href=?][data-turbo-frame=_top]", row
      refute_select "footer"
    end
    refute_includes response.body, "See all"
    refute_select "turbo-frame##{frame} a[data-turbo-frame=?]", "messages-message-center-panel"
  end

  test "my messages sidebar rows still request a turbo stream" do
    sign_in @staff
    mine = recording_studio_messages.my_message_path(DummyCatalog.support_group_recording)

    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select "[data-flat-pack--chat-layout-target=sidebar] a[href=?][data-turbo-stream]", mine
    refute_select "[data-flat-pack--chat-layout-target=sidebar] a[href=?][data-turbo-frame=_top]", mine
  end

  test "message center sidebar rows still target the panel frame" do
    sign_in @staff
    mount = recording_studio_messages.message_group_path(DummyCatalog.support_group_recording)

    get staff_message_center_path

    assert_response :success
    assert_select "[data-flat-pack--chat-layout-target=sidebar] a[href=?][data-turbo-frame=?]",
                  mount,
                  "messages-message-center-panel"
    refute_select "[data-flat-pack--chat-layout-target=sidebar] a[href=?][data-turbo-stream]", mount
  end
end
