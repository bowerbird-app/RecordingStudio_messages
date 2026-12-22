# frozen_string_literal: true

require "test_helper"

class InboxPageTest < ActiveSupport::TestCase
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
    Current.actor = @owner
    @mount = support_mount
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "latest message, actors, and readiness match per-group lookups" do
    groups = Array.new(3) do |index|
      group = RecordingStudioMessages.create_group(@mount, title: "Ready #{index}", actor: @owner)
      grant_view!(group, @viewer)
      RecordingStudioMessages.send_message(
        group_recording: group,
        body: "Line #{index}",
        actor: @owner,
        notify: false
      )
      group
    end
    page = RecordingStudioMessages::Services::InboxPage.new(groups, actor: @viewer)

    expected_actors = original_inbox_actors(groups)
    groups.each do |group|
      expected_latest = RecordingStudioMessages.message_recordings(group).last

      assert_equal expected_latest.id, page.latest_for(group).id
      assert_equal expected_actors[group.id], page.actors_for(group).map(&:id)
      assert page.ready?(group)
      assert page.unread?(group)
    end
  end

  test "the chosen line is the newest created_at, then the greatest id" do
    group = RecordingStudioMessages.create_group(@mount, title: "Ties", actor: @owner)
    grant_view!(group, @viewer)
    first = send_line(group, "First")
    second = send_line(group, "Second")
    third = send_line(group, "Third")
    rows = [first, second, third]
    tied_at = third.created_at
    rows.each { |row| row.update_columns(created_at: tied_at) }
    winner = rows.max_by(&:id)

    assert_equal winner.id, latest_id(group)
    assert_equal ruby_latest_id(group), latest_id(group)

    newest = rows.min_by(&:id)
    newest.update_columns(created_at: tied_at + 1.minute)

    assert_equal newest.id, latest_id(group)
    assert_equal ruby_latest_id(group), latest_id(group)
  end

  test "each latest root recording is already loaded" do
    groups = Array.new(3) do |index|
      group = RecordingStudioMessages.create_group(@mount, title: "Root #{index}", actor: @owner)
      grant_view!(group, @viewer)
      4.times { |line| send_line(group, "Line #{index}-#{line}") }
      group
    end
    page = RecordingStudioMessages::Services::InboxPage.new(groups, actor: @viewer)
    groups.each { |group| page.latest_for(group) }

    groups.each do |group|
      latest = page.latest_for(group)
      assert_predicate latest.association(:root_recording), :loaded?
      assert_predicate latest.association(:recordable), :loaded?
      events = latest.association(:events)
      assert_predicate events, :loaded?
      created = events.target.select { |event| event.action == "created" }
      assert_predicate created, :any?
      assert created.all? { |event| event.association(:actor).loaded? }
      assert_equal ruby_latest_id(group), latest.id
    end

    assert_equal 0, query_names { groups.each { |group| page.latest_for(group).root_recording.id } }.size
    assert_equal 0, query_names {
      groups.each do |group|
        page.latest_for(group).association(:events).target.each do |event|
          event.association(:actor).target
        end
      end
    }.size
  end

  test "one distinct-on query loads the latest line however many lines a group has" do
    groups = Array.new(2) do |index|
      group = RecordingStudioMessages.create_group(@mount, title: "Batch #{index}", actor: @owner)
      grant_view!(group, @viewer)
      send_line(group, "Only")
      group
    end

    one_line = inbox_sql(groups)
    groups.each { |group| 4.times { |line| send_line(group, "More #{line}") } }
    many_lines = inbox_sql(groups)

    assert_equal one_line.size, many_lines.size
    assert many_lines.any? { |sql| sql.include?("DISTINCT ON (recording_studio_recordings.parent_recording_id)") }
    groups.each { |group| assert_equal ruby_latest_id(group), latest_id(group) }
  end

  test "batched titles match the per-group name" do
    groups = Array.new(3) do |index|
      group = RecordingStudioMessages.create_group(@mount, title: nil, actor: @owner)
      grant_view!(group, @viewer)
      RecordingStudioMessages.send_message(
        group_recording: group,
        body: "Untitled #{index}",
        actor: @owner,
        notify: false
      )
      group
    end
    page = RecordingStudioMessages::Services::InboxPage.new(groups, actor: @viewer)

    groups.each do |group|
      expected = RecordingStudioMessages::GroupTitle.for(group, viewer: @viewer)
      assert_equal expected, page.title_for(group)
      assert_equal group.parent_recording.id, page.parent_for(group).id
    end
  end

  test "untitled rows keep a flat query count as the page grows" do
    groups = Array.new(4) do |index|
      group = RecordingStudioMessages.create_group(@mount, title: nil, actor: @owner)
      grant_view!(group, @viewer)
      RecordingStudioMessages.send_message(
        group_recording: group,
        body: "Untitled #{index}",
        actor: @owner,
        notify: false
      )
      group
    end

    snapshot_query_count(groups.take(2))
    small = snapshot_query_count(groups.take(2))
    large = snapshot_query_count(groups)

    assert_equal small, large
  end

  test "query count stays flat as the page grows" do
    groups = Array.new(4) do |index|
      group = RecordingStudioMessages.create_group(@mount, title: "Q#{index}", actor: @owner)
      grant_view!(group, @viewer)
      RecordingStudioMessages.send_message(
        group_recording: group,
        body: "Body #{index}",
        actor: @owner,
        notify: false
      )
      group
    end

    snapshot_query_count(groups.take(2))
    small = snapshot_query_count(groups.take(2))
    large = snapshot_query_count(groups)

    assert_equal small, large
  end

  private

  def support_mount
    workspace = Workspace.create!(name: "Inbox page #{SecureRandom.hex(4)}")
    root = RecordingStudio.create_root_recording!(workspace, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    root.ensure_message_mount("support", actor: @owner)
  end

  def original_inbox_actors(groups)
    RecordingStudio::Recording.unscoped.kept
                              .where(
                                parent_recording_id: groups.map(&:id),
                                recordable_type: "RecordingStudio::Access"
                              )
                              .includes(recordable: :actor)
                              .each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |recording, map|
      actor = recording.recordable&.actor
      map[recording.parent_recording_id] << actor.id if actor
    end
  end

  def grant_view!(recording, actor)
    result = RecordingStudioAccessible.grant_access(
      recording: recording,
      actor: actor,
      role: :view,
      manager_actor: @owner
    )
    raise result.error if result.failure?
  end

  def send_line(group, body)
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: body,
      actor: @owner,
      notify: false
    )
  end

  def latest_id(group)
    RecordingStudioMessages::Services::InboxPage.new([group], actor: @viewer).latest_for(group).id
  end

  def ruby_latest_id(group)
    RecordingStudio::Recording.unscoped.kept.where(
      parent_recording_id: group.id,
      recordable_type: RecordingStudioMessages::MESSAGE_TYPE
    ).order(:created_at, :id).last.id
  end

  def inbox_sql(groups)
    sql = []
    callback = lambda do |*_args, payload|
      next if payload[:name].to_s.include?("SCHEMA") || payload[:name].to_s == "CACHE"

      sql << payload[:sql].to_s
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      page = RecordingStudioMessages::Services::InboxPage.new(groups, actor: @viewer)
      groups.each { |group| page.latest_for(group) }
    end
    sql
  end

  def query_names
    names = []
    callback = lambda do |*_args, payload|
      name = payload[:name].to_s
      next if name.include?("SCHEMA") || name == "CACHE"

      names << name
    end
    ActiveRecord::Base.uncached do
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    end
    names
  end

  def snapshot_query_count(groups)
    count = 0
    callback = lambda do |*_args, payload|
      name = payload[:name].to_s
      next unless name.end_with?(" Load")
      next if name.include?("SCHEMA")
      next if name == "CACHE"

      count += 1
    end
    page = nil
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      page = RecordingStudioMessages::Services::InboxPage.new(groups, actor: @viewer)
      groups.each do |group|
        page.latest_for(group)
        page.actors_for(group)
        page.ready?(group)
        page.unread?(group)
        page.title_for(group)
        page.parent_for(group)
      end
    end
    count
  end
end
