# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class UnreadFilterTwoActorsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @previous_actor = Current.actor
    @owner = user("Owner")
    @member = user("Member")
    Current.actor = @owner
    workspace = Workspace.create!(name: "Unread #{SecureRandom.hex(3)}")
    @root = owned_root(workspace)
    grant!(@root, @member, :view)
    @mount = @root.ensure_message_mount("support", actor: @owner)
    writer = user("Writer")
    @group = RecordingStudioMessages.create_group(@mount, title: "Shared thread", actor: @owner)
    grant!(@group, @member, :view)
    grant!(@group, writer, :edit)
    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Ping for both of you",
      actor: writer,
      notify: false
    )
    RecordingStudioMessages.mark_read(group_recording: @group, actor: @member)
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "unread filter is per person on a mount inbox" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @mount.id, unread: 1)

    assert_response :success
    refute_select "[data-message-centers-pane]"
    refute_select "turbo-frame#messages-message-centers .fp-empty-state"
    refute_select "turbo-frame#messages-message-centers", text: /Shared thread/

    get recording_studio_messages.message_groups_path(mount_id: @mount.id, unread: 1)

    assert_response :success
    assert_includes response.body, "Shared thread"
    assert_includes response.body, "Ping for both of you"

    sign_out @owner
    sign_in @member
    get recording_studio_messages.message_groups_path(mount_id: @mount.id, unread: 1)

    assert_response :success
    refute_includes response.body, "Shared thread"
    refute_includes response.body, "Ping for both of you"
    assert_select ".fp-empty-state h3", text: "No unread messages right now"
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

  def grant!(recording, actor, role)
    result = RecordingStudioAccessible.grant_access(
      recording: recording,
      actor: actor,
      role: role,
      manager_actor: @owner
    )
    raise result.error if result.failure?
  end

  def owned_root(recordable)
    root = RecordingStudio.create_root_recording!(recordable, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    root
  end
end
