# frozen_string_literal: true

require "test_helper"

class MessageCentersQueryTest < ActiveSupport::TestCase
  setup do
    @previous_actor = Current.actor
    @previous_centers = RecordingStudioMessages.configuration.message_centers.dup
    RecordingStudioMessages.configuration.message_centers.clear
    @owner = user("Owner")
    @viewer = user("Viewer")
    @stranger = user("Stranger")
    Current.actor = @owner
    @workspace = Workspace.create!(name: "North #{SecureRandom.hex(3)}")
    @root = owned_root(@workspace)
    @mount = @root.ensure_message_mount("support", actor: @owner)
    @group = conversation(@mount, "North thread")
  end

  teardown do
    RecordingStudioMessages.configuration.message_centers.replace(@previous_centers)
    Current.actor = @previous_actor
  end

  test "only kept mounts the actor can open are listed" do
    hidden = owned_root(Workspace.create!(name: "South #{SecureRandom.hex(3)}"))
    hidden_mount = hidden.ensure_message_mount("support", actor: @owner)
    grant!(@root, @viewer)
    @mount.update_column(:trashed_at, Time.current)
    other = @root.ensure_message_mount("support", actor: @owner)

    rows = listed(actor: @viewer)

    assert_includes hrefs(rows), "/m/#{other.id}"
    refute_includes hrefs(rows), "/m/#{@mount.id}"
    refute_includes hrefs(rows), "/m/#{hidden_mount.id}"
    assert_equal [ "my_messages" ], rows.map(&:key) - [ other.id.to_s ]
  end

  test "a mount that was never created is not a row" do
    empty = owned_root(Workspace.create!(name: "Empty #{SecureRandom.hex(3)}"))
    grant!(empty, @viewer)
    grant!(@root, @viewer)

    assert_equal [ "/m/#{@mount.id}" ], hrefs(listed(actor: @viewer)) - [ "/mine" ]
  end

  test "an actor without parent view is omitted and does not raise" do
    assert_equal [ RecordingStudioMessages::Services::MessageCenters::MINE_KEY ], listed(actor: @stranger).map(&:key)
    assert_equal [], RecordingStudioMessages.message_centers(actor: nil)
    assert_equal 0, RecordingStudioMessages.unread_count(actor: nil, mount_recording: @mount)
  end

  test "unread count matches viewable unread conversations" do
    writer = user("Writer")
    quiet = conversation(@mount, "Quiet", sender: writer)
    RecordingStudioMessages.mark_read(group_recording: @group, actor: @owner)
    unread = RecordingStudioMessages.viewable_group_recordings(
      actor: @owner, mount_recording: @mount, unread: true
    )

    assert_equal [ quiet.id ], unread.map(&:id)
    assert_equal unread.size, RecordingStudioMessages.unread_count(actor: @owner, mount_recording: @mount)
  end

  test "my messages drops threads already counted on listed mounts" do
    grant!(@root, @viewer)
    grant!(@group, @viewer)
    hidden_root = owned_root(Workspace.create!(name: "Hidden #{SecureRandom.hex(3)}"))
    hidden_mount = hidden_root.ensure_message_mount("support", actor: @owner)
    hidden = conversation(hidden_mount, "Side thread")
    grant!(hidden, @viewer)

    rows = listed(actor: @viewer)
    mine = rows.find { |row| row.key == "my_messages" }
    listed_mount = rows.find { |row| row.href == "/m/#{@mount.id}" }

    assert_equal 1, listed_mount.unread_count
    assert_equal 1, mine.unread_count
    refute_includes hrefs(rows), "/m/#{hidden_mount.id}"
  end

  test "registry label hint icon href order and access are applied" do
    mailbox = Mailbox.create!(name: "North mailbox")
    mailbox_recording = RecordingStudio.record!(
      action: "created",
      recordable: mailbox,
      root_recording: @root,
      parent_recording: @root,
      actor: @owner
    ).recording
    inbox = mailbox_recording.ensure_message_mount("inbox", actor: @owner)
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      label: "Team help",
      hint: ->(parent) { parent.recordable.name },
      icon: "lifebuoy",
      href: ->(mount) { "/help/#{mount.id}" },
      position: 20
    )
    RecordingStudioMessages.register_message_center(
      :inbox,
      label: "Generic inbox",
      position: 50
    )
    RecordingStudioMessages.register_message_center(
      :inbox,
      parent_type: "Mailbox",
      label: "Site mailbox",
      hint: "Notes for this site",
      icon: "inbox",
      href: "/incoming",
      position: 10
    )

    rows = listed(actor: @owner)
    support = rows.find { |row| row.href == "/help/#{@mount.id}" }
    incoming = rows.find { |row| row.href == "/incoming" }

    assert_equal @workspace.name, support.label
    assert_equal @workspace.name, support.hint
    assert_equal "lifebuoy", support.icon
    assert_equal mailbox.name, incoming.label
    assert_equal "Notes for this site", incoming.hint
    assert_equal "inbox", incoming.icon
    assert_equal "/incoming", incoming.href
    assert_equal [ "my_messages", inbox.id.to_s, @mount.id.to_s ], rows.map(&:key)

    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      access: ->(_actor, _mount) { false }
    )

    refute_includes hrefs(listed(actor: @owner)), "/m/#{@mount.id}"
    assert_includes hrefs(listed(actor: @owner)), "/incoming"
  end

  test "a labelled mount still uses the parent title" do
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      label: "Team help"
    )

    names = center_query_names { listed(actor: @owner) }
    row = listed(actor: @owner).find { |item| item.key == @mount.id.to_s }

    assert_includes names, "Workspace Load"
    assert_equal @workspace.name, row.label
  end

  test "an unlabelled mount loads its parent recordable once" do
    mailbox = Mailbox.create!(name: "North mailbox")
    mailbox_recording = RecordingStudio.record!(
      action: "created",
      recordable: mailbox,
      root_recording: @root,
      parent_recording: @root,
      actor: @owner
    ).recording
    inbox = mailbox_recording.ensure_message_mount("inbox", actor: @owner)
    RecordingStudioMessages.register_message_center(:inbox, label: "Site mailbox")

    names = center_query_names { listed(actor: @owner) }
    rows = listed(actor: @owner)

    assert_includes names, "Workspace Load"
    assert_equal @workspace.name, rows.find { |item| item.key == @mount.id.to_s }.label
    assert_equal mailbox.name, rows.find { |item| item.key == inbox.id.to_s }.label
  end

  test "an unregistered mount uses the parent name inbox icon and inbox path" do
    RecordingStudioMessages.configuration.message_centers.clear

    row = listed(actor: @owner).find { |item| item.key == @mount.id.to_s }

    assert_equal @workspace.name, row.label
    assert_nil row.hint
    assert_equal "inbox", row.icon
    assert_equal "/m/#{@mount.id}", row.href
  end

  test "listing more mounts does not add one access check per mount" do
    grant!(@root, @viewer)
    2.times do |index|
      extra = owned_root(Workspace.create!(name: "More #{index} #{SecureRandom.hex(3)}"))
      extra.ensure_message_mount("support", actor: @owner)
      grant!(extra, @viewer)
    end
    listed(actor: @viewer)
    small = ancestor_query_count { listed(actor: @viewer) }

    4.times do |index|
      extra = owned_root(Workspace.create!(name: "Even more #{index} #{SecureRandom.hex(3)}"))
      extra.ensure_message_mount("support", actor: @owner)
      grant!(extra, @viewer)
    end
    large = ancestor_query_count { listed(actor: @viewer) }

    assert_equal small + 4, large
  end

  test "unread counts stay a sql count as conversations grow" do
    grant!(@root, @viewer)
    grant!(@group, @viewer)
    listed(actor: @viewer)
    small_sql = unread_sql { listed(actor: @viewer) }
    small_count = listed(actor: @viewer).find { |row| row.key == @mount.id.to_s }.unread_count

    3.times do |index|
      group = conversation(@mount, "More #{index}")
      grant!(group, @viewer)
    end
    large_sql = unread_sql { listed(actor: @viewer) }
    large_count = listed(actor: @viewer).find { |row| row.key == @mount.id.to_s }.unread_count

    assert_equal 1, small_count
    assert_equal 4, large_count
    assert_equal small_sql.size, large_sql.size
    assert large_sql.any? { |query| query.match?(/COUNT\(/i) }
    refute large_sql.any? { |query| query.match?(/FROM ["']?recording_studio_message_groups["']?/i) && query.match?(/SELECT ["']?recording_studio_message_groups["']?\.\*/i) }
  end

  test "root scope keeps my messages and drops other roots" do
    other = owned_root(Workspace.create!(name: "Other #{SecureRandom.hex(3)}"))
    other_mount = other.ensure_message_mount("support", actor: @owner)

    rows = RecordingStudioMessages.message_centers(
      actor: @owner,
      root: @root,
      inbox_path: ->(mount) { "/m/#{mount.id}" },
      mine_path: "/mine"
    )

    assert_equal [ "my_messages", @mount.id.to_s ], rows.map(&:key)
    assert_includes hrefs(rows), "/m/#{@mount.id}"
    refute_includes hrefs(rows), "/m/#{other_mount.id}"
  end

  private

  def ancestor_query_count
    unread_sql { yield }.count { |query| query.include?("WITH RECURSIVE ancestors") }
  end

  def unread_sql
    sql = []
    callback = lambda do |*_args, payload|
      next if payload[:name].to_s.include?("SCHEMA") || payload[:name].to_s == "CACHE"

      sql << payload[:sql].to_s
    end
    ActiveRecord::Base.uncached do
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    end
    sql
  end

  def center_query_names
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

  def listed(actor:)
    RecordingStudioMessages.message_centers(
      actor: actor,
      inbox_path: ->(mount) { "/m/#{mount.id}" },
      mine_path: "/mine"
    )
  end

  def hrefs(rows)
    rows.map(&:href)
  end

  def conversation(mount, title, sender: @owner)
    group = RecordingStudioMessages.create_group(mount, title: title, actor: @owner)
    grant!(group, sender, :edit) unless sender == @owner
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: title,
      actor: sender,
      notify: false
    )
    group
  end

  def user(name)
    User.create!(
      email: "#{name.parameterize}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: name
    )
  end

  def owned_root(recordable)
    root = RecordingStudio.create_root_recording!(recordable, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    root
  end

  def grant!(recording, actor, role = :view)
    result = RecordingStudioAccessible.grant_access(
      recording: recording,
      actor: actor,
      role: role,
      manager_actor: @owner
    )
    raise result.error if result.failure?
  end
end
