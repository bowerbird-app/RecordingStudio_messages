# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class ThreadPanelClickTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @previous_actor = Current.actor
    @owner = user("Owner")
    Current.actor = @owner
    workspace = Workspace.create!(name: "Click #{SecureRandom.hex(3)}")
    @root = owned_root(workspace)
    @mount = @root.ensure_message_mount("support", actor: @owner)
    @empty = RecordingStudioMessages.create_group(@mount, title: "Empty starter", actor: @owner)
    @thread = RecordingStudioMessages.create_group(@mount, title: "Press kit cover question", actor: @owner)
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

  test "clicking a conversation opens it in the panel frame" do
    sign_in @owner
    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_select "a[href=?][data-turbo-frame=?]",
                  recording_studio_messages.message_group_path(@thread),
                  "messages-message-center-panel"

    get recording_studio_messages.message_group_path(@thread),
        headers: { "Turbo-Frame" => "messages-message-center-panel" }

    assert_response :success
    assert_includes response.body, "Please send the cover."
    assert_select "textarea[name='message[body]']"
    refute_select ".fp-empty-state"

    get recording_studio_messages.message_group_path(@empty),
        headers: { "Turbo-Frame" => "messages-message-center-panel" }

    assert_response :success
    assert_select "textarea[name='message[body]']"
    assert_select "[data-flat-pack-chat-panel-part=header]"
  end

  private

  def user(name)
    User.create!(
      email: "#{name.parameterize}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      confirmed_at: Time.current,
      name: name
    )
  end

  def owned_root(recordable)
    root = RecordingStudio.create_root_recording!(recordable, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    root
  end
end
