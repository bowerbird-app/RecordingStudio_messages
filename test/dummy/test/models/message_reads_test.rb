# frozen_string_literal: true

require "test_helper"

class MessageReadsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @previous_actor = Current.actor
    @owner = User.create!(
      email: "owner-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Owner"
    )
    @viewer = User.create!(
      email: "viewer-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Viewer"
    )
    @other = User.create!(
      email: "other-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Other"
    )
    Current.actor = @owner
    @mount = support_mount
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "another actor's send is unread for the recipient and not for the sender" do
    group = open_conversation("Ping")
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Hello from owner",
      actor: @owner,
      notify: false
    )

    assert RecordingStudioMessages.unread?(group_recording: group, actor: @viewer)
    refute RecordingStudioMessages.unread?(group_recording: group, actor: @owner)
    assert_equal 1, RecordingStudioMessages.unread_count(actor: @viewer)
    assert_equal 0, RecordingStudioMessages.unread_count(actor: @owner)
  end

  test "mark_read is private to the actor and refuses a stranger" do
    group = open_conversation("Private cursor")
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Secret line",
      actor: @owner,
      notify: false
    )
    stranger = User.create!(
      email: "stranger-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Stranger"
    )

    RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer)

    refute RecordingStudioMessages.unread?(group_recording: group, actor: @viewer)
    assert RecordingStudioMessages.unread?(group_recording: group, actor: @other)
    refute RecordingStudioMessages.unread?(group_recording: group, actor: stranger)
    assert_raises(RecordingStudioMessages::NotAuthorized) do
      RecordingStudioMessages.mark_read(group_recording: group, actor: stranger)
    end
  end

  test "backfill marks existing membership as read" do
    group = open_conversation("Historic")
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Already here",
      actor: @owner,
      notify: false
    )
    RecordingStudioMessages::MessageRead.where(actor_id: @viewer.id).delete_all
    assert RecordingStudioMessages.unread?(group_recording: group, actor: @viewer)

    RecordingStudioMessages::Services::MessageReads.backfill_existing_as_read!

    refute RecordingStudioMessages.unread?(group_recording: group, actor: @viewer)
  end

  test "unread filter keeps keyset paging" do
    groups = Array.new(3) do |index|
      group = open_conversation("U#{index}")
      RecordingStudioMessages.send_message(
        group_recording: group,
        body: "Line #{index}",
        actor: @owner,
        notify: false
      )
      stamp_last_message_at!(group, Time.zone.parse("2026-06-01 12:0#{index}:00"))
      group
    end
    RecordingStudioMessages.mark_read(group_recording: groups[1], actor: @viewer)

    page = RecordingStudioMessages.my_group_recordings(actor: @viewer, unread: true, limit: 1)
    rest = RecordingStudioMessages.my_group_recordings(
      actor: @viewer,
      unread: true,
      limit: 1,
      after: page.last
    )

    assert_equal [ "U2" ], titles(page)
    assert_equal [ "U0" ], titles(rest)
    assert page.is_a?(ActiveRecord::Relation)
    assert rest.is_a?(ActiveRecord::Relation)
  end

  test "unread_count query count stays flat as the inbox grows" do
    2.times { |index| seed_unread("Small #{index}") }
    small = snapshot_unread_count_queries
    2.times { |index| seed_unread("Large #{index}") }
    large = snapshot_unread_count_queries

    assert_equal small, large
    assert_equal 4, RecordingStudioMessages.unread_count(actor: @viewer)
  end

  test "mark_read stores the newest line without loading events or the recordable" do
    group = seed_unread("Cursor")
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Later line",
      actor: @owner,
      notify: false
    )

    names = query_names { RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer) }
    latest = RecordingStudioMessages.latest_message_recording(group)
    read = RecordingStudioMessages::MessageRead.find_by!(
      actor_id: @viewer.id,
      message_group_recording_id: group.id
    )

    refute_includes names, "RecordingStudio::Event Load"
    refute_includes names, "RecordingStudioMessages::Message Load"
    assert_equal latest.id, read.last_read_message_recording_id
    assert_equal latest.created_at.to_i, read.last_read_at.to_i
  end

  test "latest_message_recording loads one row and skips the thread preloads" do
    group = seed_unread("Slim")
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Second",
      actor: @owner,
      notify: false
    )
    loaded = nil
    names = query_names { loaded = RecordingStudioMessages.latest_message_recording(group) }
    expected = RecordingStudio::Recording.unscoped.kept.where(
      parent_recording_id: group.id,
      recordable_type: RecordingStudioMessages::MESSAGE_TYPE
    ).order(:created_at, :id).last

    assert_equal [ "RecordingStudio::Recording Load" ], names
    assert_equal expected.id, loaded.id
    assert_equal expected.created_at.to_i, loaded.created_at.to_i
  end

  test "mark_read skips the write when the cursor is already on the latest line" do
    group = seed_unread("Caught up")
    RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer)
    read = RecordingStudioMessages::MessageRead.find_by!(
      actor_id: @viewer.id,
      message_group_recording_id: group.id
    )
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Notice after the cursor",
      actor: @owner,
      url: "/caught-up"
    )
    perform_notify_jobs
    RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer)
    notice = notice_for(group, @viewer)
    notice.update!(read_at: nil)
    updated_at = read.reload.updated_at

    sql = capture_sql { RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer) }

    assert_equal updated_at.to_i, read.reload.updated_at.to_i
    assert_nil notice.reload.read_at
    refute sql.any? { |statement| statement.match?(/recording_studio_message_reads/i) && statement.match?(/\A\s*(INSERT|UPDATE)/i) }
    refute sql.any? { |statement| statement.match?(/recording_studio_notifications/i) && statement.match?(/\A\s*UPDATE/i) }
  end

  test "authorized mark_read does not repeat the view check" do
    group = seed_unread("Already allowed")

    sql = capture_sql do
      RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer, authorized: true)
    end

    refute sql.any? { |statement| statement.include?("recording_studio_accesses") }
    refute RecordingStudioMessages.unread?(group_recording: group, actor: @viewer)
  end

  test "record_cursor! is private" do
    reader = RecordingStudioMessages::Services::MessageReads.new(actor: @viewer)

    refute_includes reader.public_methods, :record_cursor!
    assert_includes reader.private_methods, :record_cursor!
  end

  test "mark_read advances when two lines share a time and the cursor points at the other line" do
    group = seed_unread("Same time")
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Same moment",
      actor: @owner,
      notify: false
    )
    lines = RecordingStudio::Recording.unscoped.kept.where(
      parent_recording_id: group.id,
      recordable_type: RecordingStudioMessages::MESSAGE_TYPE
    ).to_a
    stamp = lines.first.created_at
    lines.each { |line| line.update_columns(created_at: stamp) }
    latest = lines.max_by { |line| [line.reload.created_at, line.id] }
    earlier = (lines - [latest]).first
    RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer)
    read = RecordingStudioMessages::MessageRead.find_by!(
      actor_id: @viewer.id,
      message_group_recording_id: group.id
    )
    read.update!(last_read_message_recording_id: earlier.id, last_read_at: stamp)

    RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer)

    assert_equal latest.id, read.reload.last_read_message_recording_id
  end

  test "mark_read clears that conversation's message_received notices only" do
    kept = open_conversation("Keep bell")
    cleared = open_conversation("Clear bell")
    RecordingStudioMessages.send_message(
      group_recording: kept,
      body: "Stay unread in the bell",
      actor: @owner,
      url: "/kept"
    )
    RecordingStudioMessages.send_message(
      group_recording: cleared,
      body: "Open this one",
      actor: @owner,
      url: "/cleared"
    )
    perform_notify_jobs

    RecordingStudioMessages.mark_read(group_recording: cleared, actor: @viewer)

    assert_not_nil notice_for(cleared, @viewer).read_at
    assert_nil notice_for(kept, @viewer).read_at
  end

  test "unread_ids_among skips a trashed conversation" do
    group = seed_unread("Trashed thread")

    assert_includes unread_ids(group), group.id

    group.update_columns(trashed_at: Time.current)

    refute_includes unread_ids(group), group.id
    assert_nil RecordingStudioMessages::Services::LiveRecording.find(group.id)
  end

  test "unread_ids_among runs when no kept filter is registered" do
    group = seed_unread("Unfiltered thread")
    group.update_columns(trashed_at: Time.current)
    RecordingStudio.unregister_recording_filter(:trashable)

    assert_equal "1=1", RecordingStudio.kept_sql
    assert_includes unread_ids(group), group.id
    assert_equal group.id, RecordingStudioMessages::Services::LiveRecording.find(group.id).id
  ensure
    RecordingStudio.unregister_recording_filter(:trashable)
    RecordingStudioTrashable::RecordingFilter.register!
  end

  private

  def support_mount
    workspace = Workspace.create!(name: "Reads #{SecureRandom.hex(4)}")
    root = RecordingStudio.create_root_recording!(workspace, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    root.ensure_message_mount("support", actor: @owner)
  end

  def open_conversation(title)
    group = RecordingStudioMessages.create_group(@mount, title: title, actor: @owner)
    grant!(group, @viewer)
    grant!(group, @other)
    group
  end

  def seed_unread(title)
    group = open_conversation(title)
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Unread #{title}",
      actor: @owner,
      notify: false
    )
    group
  end

  def grant!(recording, actor)
    result = RecordingStudioAccessible.grant_access(
      recording: recording,
      actor: actor,
      role: :view,
      manager_actor: @owner
    )
    raise result.error if result.failure?
  end

  def stamp_last_message_at!(recording, time)
    RecordingStudioMessages::MessageGroup.unscoped.where(id: recording.recordable_id).update_all(
      last_message_at: time
    )
    recording.recordable.reload
  end

  def unread_ids(group)
    RecordingStudioMessages::Services::MessageReads.unread_ids_among([group.id], actor: @viewer)
  end

  def titles(recordings)
    recordings.map { |recording| recording.recordable.title }
  end

  def notice_for(group, recipient)
    RecordingStudioNotifications::Notification.where(
      notification_type: %w[message_received message_received_personal],
      recipient: recipient
    ).find { |note| note.metadata["message_group_id"] == group.id }
  end

  def capture_sql
    statements = []
    callback = lambda do |*_args, payload|
      sql = payload[:sql].to_s
      name = payload[:name].to_s
      next if name.include?("SCHEMA") || name == "CACHE"
      next if sql.match?(/\A(?:BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)\b/i)

      statements << sql
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    statements
  end

  def query_names
    names = []
    callback = lambda do |*_args, payload|
      name = payload[:name].to_s
      sql = payload[:sql].to_s
      next if name.include?("SCHEMA") || name == "CACHE"
      next if sql.match?(/\A(?:BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)\b/i)

      names << name
    end
    ActiveRecord::Base.uncached do
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    end
    names
  end

  def snapshot_unread_count_queries
    count = 0
    callback = lambda do |*_args, payload|
      sql = payload[:sql].to_s
      next if payload[:name].to_s.include?("SCHEMA")
      next if payload[:name].to_s == "CACHE"
      next if sql.start_with?("TRANSACTION", "BEGIN", "COMMIT", "SAVEPOINT", "RELEASE")

      count += 1
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      RecordingStudioMessages.unread_count(actor: @viewer)
    end
    count
  end
end
