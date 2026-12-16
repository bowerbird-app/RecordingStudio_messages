# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class InheritedThreadFacesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @previous_actor = Current.actor
    @owner = user("Owner")
    @viewer = user("Viewer")
    Current.actor = @owner
    workspace = Workspace.create!(name: "Inherited faces #{SecureRandom.hex(3)}")
    @root = owned_root(workspace)
    mailbox = Mailbox.create!(name: "Inherited faces mailbox")
    mailbox_recording = RecordingStudio.record!(
      action: "created",
      recordable: mailbox,
      root_recording: @root,
      parent_recording: @root,
      actor: @owner
    ).recording
    @mount = mailbox_recording.ensure_message_mount("inbox", actor: @owner)
    @group = RecordingStudioMessages.create_group(@mount, title: "Inherited thread", actor: @owner)
    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Inherited body",
      actor: @owner,
      notify: false
    )
    grant!(@root, @viewer, :view)
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "a manager does not see the thread on the message centers page" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @mount.id)

    assert_inherited_thread
    assert_response :success
    refute_select "[data-message-centers-pane]"
    refute_select "turbo-frame#messages-message-centers .fp-empty-state"
    refute_includes response.body, "Inherited thread"
    refute_includes css_select("turbo-frame#messages-message-centers").text, "Inherited body"
  end

  test "a manager sees one inherited face group on the full-page show" do
    sign_in @owner
    get recording_studio_messages.message_group_path(@group)

    assert_inherited_thread
    assert_response :success
    assert_one_panel_face_group
  end

  test "a hide_access inherited owner sees one face group on the full-page show" do
    original_options = RecordingStudio.capability_options(:messages, for: Mailbox)
    RecordingStudio.set_capability_options(
      :messages,
      on: Mailbox,
      **original_options.merge(hide_access: [:inbox])
    )

    sign_in @owner
    get recording_studio_messages.message_group_path(@group)

    assert_inherited_thread
    assert RecordingStudioMessages.hide_access?(@mount)
    assert_response :success
    assert_one_panel_face_group
    refute_includes response.body, "Manage access"
    refute_includes response.body, "+ Access"
    assert_includes response.body, "Inherited body"
  ensure
    if original_options
      RecordingStudio.set_capability_options(:messages, on: Mailbox, **original_options)
    end
  end

  test "a manager sees one inherited face group on My Messages" do
    sign_in @owner
    get recording_studio_messages.my_message_path(@group)

    assert_inherited_thread
    assert_response :success
    assert_one_panel_face_group
  end

  test "a viewer does not see the thread on the message centers page" do
    sign_in @viewer
    get recording_studio_messages.message_centers_path(center: @mount.id)

    assert_inherited_thread
    assert_response :success
    refute_select "[data-message-centers-pane]"
    refute_select "turbo-frame#messages-message-centers .fp-empty-state"
    refute_includes css_select("turbo-frame#messages-message-centers").text, "Inherited thread"
    refute_includes response.body, "Manage access"
    refute_includes response.body, "+ Access"
  end

  test "a viewer sees one inherited face group on the full-page show" do
    sign_in @viewer
    get recording_studio_messages.message_group_path(@group)

    assert_inherited_thread
    assert_response :success
    assert_one_panel_face_group
    refute_includes response.body, "Manage access"
    refute_includes response.body, "+ Access"
  end

  test "a viewer sees one inherited face group on My Messages" do
    sign_in @viewer
    get recording_studio_messages.my_message_path(@group)

    assert_inherited_thread
    assert_response :success
    assert_one_panel_face_group
    refute_includes response.body, "Manage access"
    refute_includes response.body, "+ Access"
  end

  private

  def assert_inherited_thread
    assert_equal [], RecordingStudioMessages.granted_actors(@group)
    assert RecordingStudioAccessible.authorized?(actor: @owner, recording: @group, role: :view)
    assert RecordingStudioAccessible.authorized?(actor: @viewer, recording: @group, role: :view)
  end

  def assert_one_panel_face_group
    assert_select ".flat-pack--chat-panel [style*='--fp-avatar-overlap']", count: 1
  end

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
