# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class ConversationAccessTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @previous_actor = Current.actor
    @owner = user("Owner")
    @viewer = user("Viewer")
    @stranger = user("Stranger")
    Current.actor = @owner
    workspace = Workspace.create!(name: "Access #{SecureRandom.hex(3)}")
    @root = owned_root(workspace)
    @mount = @root.ensure_message_mount("support", actor: @owner)
    @group = RecordingStudioMessages.create_group(@mount, title: "Private thread", actor: @owner)
    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Only members",
      actor: @owner,
      notify: false
    )
    grant!(@group, @viewer, :view)
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "a non-member cannot open the panel" do
    sign_in @stranger
    get recording_studio_messages.message_group_path(@group)

    assert_response :redirect
    refute_includes response.body, "Only members"
  end

  test "a viewer can read the panel and is denied Access" do
    sign_in @viewer
    get recording_studio_messages.message_group_path(@group)

    assert_response :success
    assert_includes response.body, "Only members"
    assert_includes response.body, "Private thread"
    refute_includes response.body, "+ Access"
    refute_includes response.body, "Manage access"
    assert_match(/--fp-avatar-overlap|flat-pack--avatar/i, response.body)
  end

  test "a viewer sees faces and no plus access when hide_access is on" do
    original_options = RecordingStudio.capability_options(:messages, for: Workspace)
    RecordingStudio.set_capability_options(
      :messages,
      on: Workspace,
      **original_options.merge(hide_access: [:support])
    )

    sign_in @viewer
    get recording_studio_messages.message_group_path(@group)

    assert_response :success
    assert_includes response.body, "Only members"
    refute_includes response.body, "+ Access"
    refute_includes response.body, "Manage access"
    assert_match(/--fp-avatar-overlap|flat-pack--avatar/i, response.body)
  ensure
    if original_options
      RecordingStudio.set_capability_options(:messages, on: Workspace, **original_options)
    end
  end

  test "a viewer cannot open the access path" do
    sign_in @viewer
    get "/recording_studio_accessible/recordings/#{@group.id}/accesses"

    assert_response :forbidden
  end

  test "a stranger cannot open the access path" do
    sign_in @stranger
    get "/recording_studio_accessible/recordings/#{@group.id}/accesses"

    assert_response :forbidden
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
