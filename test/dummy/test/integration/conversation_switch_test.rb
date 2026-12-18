# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class ConversationSwitchTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @previous_actor = Current.actor
    @owner = User.create!(
      email: "switch-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      confirmed_at: Time.current,
      name: "Owner"
    )
    Current.actor = @owner
    workspace = Workspace.create!(name: "Switch #{SecureRandom.hex(3)}")
    root = RecordingStudio.create_root_recording!(workspace, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    @mount = root.ensure_message_mount("support", actor: @owner)
    @thread = RecordingStudioMessages.create_group(@mount, title: "Press kit", actor: @owner)
    RecordingStudioMessages.send_message(
      group_recording: @thread,
      body: "Please send the cover.",
      actor: @owner,
      notify: false
    )
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "message center rows wire instant click feedback on the panel" do
    sign_in @owner
    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_instant_switch_markup
    assert_select "a.flat-pack-list-item-link[data-turbo-frame=?]", "messages-message-center-panel"
  end

  test "my messages rows wire the same instant click feedback" do
    sign_in @owner
    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_instant_switch_markup
    assert_select "a.flat-pack-list-item-link[data-turbo-stream=?]", "true"
  end

  test "a my messages stream replaces the panel and leaves the loading overlay outside it" do
    sign_in @owner
    get recording_studio_messages.my_message_path(@thread), as: :turbo_stream

    assert_response :success
    assert_equal Mime[:turbo_stream], response.media_type
    assert_includes response.body, %(turbo-stream action="update" target="messages-message-center-panel")
    refute_includes response.body, "messages-panel-loading"
  end

  private

  def assert_instant_switch_markup
    assert_select "[data-controller~='recording-studio-messages--conversation-switch'] a.flat-pack-list-item-link"
    assert_select "[data-controller~='recording-studio-messages--conversation-switch'] turbo-frame#messages-message-center-panel"
    assert_select ".relative > .messages-panel-loading.hidden"
    assert_select "turbo-frame#messages-message-center-panel .messages-panel-loading", count: 0
    assert_select "[data-flat-pack--chat-layout-target='sidebar'] a.flat-pack-list-item-link"
    refute_includes response.body, "#messages-message-center-panel[busy]"
    refute_includes response.body, "#messages-message-center-panel[aria-busy=\"true\"]"
    refute_includes response.body, "messages-panel-loading { display"
  end
end
