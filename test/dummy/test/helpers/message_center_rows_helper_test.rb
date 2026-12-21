# frozen_string_literal: true

require "test_helper"

class MessageCenterRowsHelperTest < ActionView::TestCase
  include RecordingStudioMessages::MessageCenterHelper

  setup do
    @previous_actor = Current.actor
    @owner = User.create!(
      email: "owner-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Owner"
    )
    Current.actor = @owner
    workspace = Workspace.create!(name: "Rows #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(workspace, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @owner)
    raise result.error if result.failure?

    @mount = @root.ensure_message_mount("support", actor: @owner)
    group = RecordingStudioMessages.create_group(@mount, title: "Desk notes", actor: @owner)
    RecordingStudioMessages.send_message(
      group_recording: group, body: "The quieter crop is in.", actor: @owner, notify: false
    )
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "message center rows are built once per actor and root" do
    first = message_center_rows(actor: @owner, root: @root)
    queries = capture_sql { @second = message_center_rows(actor: @owner, root: @root) }

    assert_equal first.map(&:key), @second.map(&:key)
    assert_equal first.object_id, @second.object_id
    assert_equal [], queries
  end

  test "a different root rebuilds the rows" do
    message_center_rows(actor: @owner, root: @root)
    other = RecordingStudio.create_root_recording!(
      Workspace.create!(name: "Other #{SecureRandom.hex(4)}"), actor: @owner
    )
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: other, actor: @owner)
    raise result.error if result.failure?

    queries = capture_sql { message_center_rows(actor: @owner, root: other) }

    assert_operator queries.size, :>, 0
  end

  private

  def capture_sql
    queries = []
    callback = lambda do |*_args, payload|
      queries << payload[:sql].to_s unless payload[:name].to_s == "SCHEMA"
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    queries
  end
end
