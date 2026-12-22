# frozen_string_literal: true

require "test_helper"

class MessagesOverviewCacheKeyTest < ActiveSupport::TestCase
  setup do
    @previous_actor = Current.actor
    @owner = user("Owner")
    @viewer = user("Viewer")
    @other = user("Other")
    Current.actor = @owner
    @mount = support_mount
    grant_view!(@root, @viewer)
    grant_view!(@root, @other)
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "a blank actor skips the dashboard fragment" do
    assert_nil cache_key(actor: nil, mounts: [@mount])
  end

  test "the same actor and inbox keep one key until the inbox changes" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)

    first = cache_key(actor: @viewer, mounts: [@mount])
    second = cache_key(actor: @viewer, mounts: [@mount])

    assert_equal first, second
    assert_includes first, "messages-overview-v2"
    assert_includes first, "User/#{@viewer.id}"
  end

  test "two actors get different keys for the same mounts" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    open_conversation(@mount, "Other desk", "A second grant.", actor: @other)

    refute_equal cache_key(actor: @viewer, mounts: [@mount]), cache_key(actor: @other, mounts: [@mount])
  end

  test "a new message changes the key" do
    group = open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    before = cache_key(actor: @viewer, mounts: [@mount])

    RecordingStudioMessages.send_message(
      group_recording: group, body: "A later line.", actor: @owner, notify: false
    )

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "marking a conversation read changes the key" do
    group = open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    before = cache_key(actor: @viewer, mounts: [@mount])

    RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer)

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "marking an older conversation read changes the key when a newer read exists" do
    older = open_conversation(@mount, "Older desk", "First line.", actor: @viewer)
    RecordingStudioMessages.mark_read(group_recording: older, actor: @viewer)
    newer = open_conversation(@mount, "Newer desk", "Later line.", actor: @viewer)
    RecordingStudioMessages.mark_read(group_recording: newer, actor: @viewer)
    RecordingStudioMessages.send_message(
      group_recording: older, body: "Older again.", actor: @owner, notify: false
    )
    before = cache_key(actor: @viewer, mounts: [@mount])

    RecordingStudioMessages.mark_read(group_recording: older, actor: @viewer)

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "trashing a dependent grant manager changes the key" do
    group = hidden_conversation(@mount, "Dependent desk", "Needs the manager grant.")
    manager = RecordingStudioAccessible.access_recordings_for_actor(
      recording: group, actor: @owner
    ).first
    result = RecordingStudioAccessible.grant_access(
      recording: group, actor: @viewer, role: :view, manager_actor: @owner, depends_on: manager
    )
    raise result.error if result.failure?
    before = cache_key(actor: @viewer, mounts: [@mount])

    manager.update!(trashed_at: Time.current)

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "revoking the root grant changes the key" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    before = cache_key(actor: @viewer, mounts: [@mount])

    access_recording = RecordingStudioAccessible.access_recordings_for_actor(
      recording: @root, actor: @viewer
    ).first
    result = RecordingStudioAccessible.revoke_access(
      recording: @root, access_recording:, manager_actor: @owner
    )
    raise result.error if result.failure?

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "renaming a person changes the key" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    before = cache_key(actor: @viewer, mounts: [@mount])

    @viewer.update!(name: "Renamed viewer")

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "renaming a workspace changes the key" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    before = cache_key(actor: @viewer, mounts: [@mount])

    @root.revise(@root, actor: @owner) { |workspace| workspace.name = "Renamed workspace" }

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "renaming a mailbox changes the key" do
    mailbox_mount = empty_inbox_mount
    open_conversation(mailbox_mount, "Mailbox desk", "On the mailbox.", actor: @viewer)
    before = cache_key(actor: @viewer, mounts: [mailbox_mount])

    mailbox = mailbox_mount.parent_recording
    @root.revise(mailbox, actor: @owner) { |record| record.name = "Renamed mailbox" }

    refute_equal before, cache_key(actor: @viewer, mounts: [mailbox_mount])
  end

  test "a new grant changes the key" do
    group = hidden_conversation(@mount, "Hidden desk", "Do not leak this sibling.")
    before = cache_key(actor: @viewer, mounts: [@mount])

    grant_view!(group, @viewer)

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "revoking a grant changes the key" do
    group = open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    before = cache_key(actor: @viewer, mounts: [@mount])

    access_recording = RecordingStudioAccessible.access_recordings_for_actor(
      recording: group, actor: @viewer
    ).first
    result = RecordingStudioAccessible.revoke_access(
      recording: group, access_recording:, manager_actor: @owner
    )
    raise result.error if result.failure?

    refute_equal before, cache_key(actor: @viewer, mounts: [@mount])
  end

  test "widget config and listed mounts change the key" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    other = empty_inbox_mount

    base = cache_key(actor: @viewer, mounts: [@mount], mine: true, limit: 5, title: "Messages")

    refute_equal base, cache_key(actor: @viewer, mounts: [@mount], mine: false, limit: 5, title: "Messages")
    refute_equal base, cache_key(actor: @viewer, mounts: [@mount], mine: true, limit: 2, title: "Messages")
    refute_equal base, cache_key(actor: @viewer, mounts: [@mount], mine: true, limit: 5, title: "Desk")
    refute_equal base, cache_key(actor: @viewer, mounts: [@mount, other], mine: true, limit: 5, title: "Messages")
  end

  test "cached overview html has no expiring storage urls" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.", actor: @viewer)
    html = render_overview(actor: @viewer, mounts: [@mount])

    refute_match(%r{https?://[^"' ]*(X-Amz-|Signature=|X-Goog-Signature)}, html)
    refute_includes html, "/rails/active_storage/"
    refute_includes html, "blob_signed_id"
  end

  private

  def cache_key(actor:, mounts:, mine: true, limit: 5, title: "Messages")
    RecordingStudioMessages::MessagesOverview.cache_key(
      actor,
      { title:, mine:, mounts:, limit: }
    )
  end

  def user(name)
    User.create!(
      email: "#{name.downcase}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name:
    )
  end

  def support_mount
    workspace = Workspace.create!(name: "Cache #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(workspace, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @owner)
    raise result.error if result.failure?

    @root.ensure_message_mount("support", actor: @owner)
  end

  def empty_inbox_mount
    mailbox = Mailbox.create!(name: "Cache mailbox #{SecureRandom.hex(4)}")
    mailbox_recording = RecordingStudio.record!(
      action: "created", recordable: mailbox, root_recording: @root, parent_recording: @root, actor: @owner
    ).recording
    mailbox_recording.ensure_message_mount("inbox", actor: @owner)
  end

  def grant_view!(recording, actor)
    result = RecordingStudioAccessible.grant_access(recording:, actor:, role: :view, manager_actor: @owner)
    raise result.error if result.failure?
  end

  def open_conversation(mount, title, body, actor:)
    group = hidden_conversation(mount, title, body)
    grant_view!(group, actor)
    group
  end

  def hidden_conversation(mount, title, body)
    Current.actor = @owner
    group = RecordingStudioMessages.create_group(mount, title:, actor: @owner)
    RecordingStudioMessages.send_message(group_recording: group, body:, actor: @owner, notify: false)
    group
  end

  def render_overview(...)
    controller = HomeController.new
    controller.request = ActionDispatch::TestRequest.create
    controller.response = ActionDispatch::TestResponse.new
    controller.view_context.render(RecordingStudioMessages::MessagesOverview.new(...))
  end
end
