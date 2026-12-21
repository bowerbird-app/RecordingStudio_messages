# frozen_string_literal: true

require "test_helper"

class MessagesOverviewTest < ActiveSupport::TestCase
  setup do
    @previous_actor = Current.actor
    @owner = User.create!(email: "owner-#{SecureRandom.hex(4)}@example.com", password: "Password123!",
                          password_confirmation: "Password123!", name: "Owner")
    @viewer = User.create!(email: "viewer-#{SecureRandom.hex(4)}@example.com", password: "Password123!",
                           password_confirmation: "Password123!", name: "Viewer")
    @stranger = User.create!(email: "stranger-#{SecureRandom.hex(4)}@example.com", password: "Password123!",
                             password_confirmation: "Password123!", name: "Stranger")
    Current.actor = @owner
    @mount = support_mount
  end

  teardown do
    Current.actor = @previous_actor
    remove_dashboard_stub
  end

  test "one list labels each source, links the header, and counts a shared conversation once" do
    shared = open_conversation(@mount, "Desk notes", "The quieter crop is in.")
    other = open_conversation(empty_inbox_mount, "Personal note", "Only in my messages.")

    html = render_overview(actor: @viewer, mounts: [{ mount: @mount, label: "Press desk" }])
    fragment = Nokogiri::HTML.fragment(html)
    centers = recording_studio_messages_path(:message_centers_path)

    assert_equal "ready", fragment.at_css("[data-messages-overview]")["data-messages-overview"]
    assert_equal "Messages", fragment.at_css("h2 a").text.strip
    assert_equal centers, fragment.at_css("h2 a")["href"]
    assert_equal "_top", fragment.at_css("h2 a")["data-turbo-frame"]
    assert_equal 1, fragment.css("p").count { |node| node.text.strip == "Desk notes" }
    assert_includes html, "Press desk: The quieter crop is in."
    assert_includes html, "My Messages: Only in my messages."
    assert_equal recording_studio_messages_path(:message_group_path, shared), row_href(fragment, "Desk notes")
    assert_equal recording_studio_messages_path(:my_message_path, other), row_href(fragment, "Personal note")
    assert_equal "_top", fragment.at_css("a[href='#{row_href(fragment, 'Desk notes')}']")["data-turbo-frame"]
    assert_equal "2 unread", fragment.at_css("[aria-label$='unread']")["aria-label"]
  end

  test "an actor without grants sees the empty state and no conversation text" do
    open_conversation(@mount, "Private desk", "Do not leak this line.")

    html = render_overview(actor: @stranger, mounts: [@mount])

    assert_includes html, "Messages"
    assert_includes html, "No messages yet"
    assert_includes html, "data-messages-overview=\"empty\""
    assert_includes html, recording_studio_messages_path(:message_centers_path)
    refute_includes html, "Private desk"
    refute_includes html, "Do not leak this line."
    assert_nil Nokogiri::HTML.fragment(html).at_css("[aria-label$='unread']")
  end

  test "a conversation on another root stays out of the rows and the unread count" do
    open_conversation(@mount, "Visible desk", "This one is allowed.")
    foreign = foreign_mount
    hidden_conversation(foreign, "Secret ledger", "Do not leak the other root.")

    html = render_overview(actor: @viewer, mounts: [@mount, foreign])

    assert_includes html, "Visible desk"
    refute_includes html, "Secret ledger"
    refute_includes html, "Do not leak the other root."
    assert_equal "1 unread", Nokogiri::HTML.fragment(html).at_css("[aria-label$='unread']")["aria-label"]
  end

  test "a conversation without a view grant on the same mount is left out" do
    open_conversation(@mount, "Visible desk", "This one is allowed.")
    hidden_conversation(@mount, "Hidden desk", "Do not leak this sibling.")

    html = render_overview(actor: @viewer, mounts: [@mount])

    assert_includes html, "Visible desk"
    refute_includes html, "Hidden desk"
    refute_includes html, "Do not leak this sibling."
  end

  test "limit keeps the newest rows and the badge still counts the rest" do
    open_conversation(@mount, "Older note", "First line.")
    open_conversation(@mount, "Middle note", "Second line.")
    open_conversation(@mount, "Newest note", "Third line.")

    html = render_overview(actor: @viewer, mounts: [@mount], limit: 2)
    names = Nokogiri::HTML.fragment(html).css("p").map { |node| node.text.strip }

    assert_equal "Newest note", names.first
    assert_includes names, "Middle note"
    refute_includes html, "Older note"
    assert_equal "3 unread", Nokogiri::HTML.fragment(html).at_css("[aria-label$='unread']")["aria-label"]
  end

  test "mine false lists only the mounts that were passed" do
    open_conversation(@mount, "Press note", "From the center.")
    open_conversation(empty_inbox_mount, "Personal note", "Only in my messages.")

    html = render_overview(actor: @viewer, mine: false, mounts: [{ mount: @mount, label: "Press desk" }])

    assert_includes html, "Press desk: From the center."
    refute_includes html, "Personal note"
    refute_includes html, "My Messages:"
  end

  test "a placeholder with no message is not a row" do
    open_conversation(@mount, "Ready", "The stills are in.")
    placeholder_group(@mount, "Press draft")

    html = render_overview(actor: @viewer, mounts: [@mount])

    assert_includes html, "Ready"
    refute_includes html, "Press draft"
  end

  test "marking the only conversation read hides the badge" do
    group = open_conversation(@mount, "Ready", "The stills are in.")
    RecordingStudioMessages.mark_read(group_recording: group, actor: @viewer)

    html = render_overview(actor: @viewer, mounts: [@mount])

    assert_includes html, "Ready"
    assert_nil Nokogiri::HTML.fragment(html).at_css("[aria-label$='unread']")
  end

  test "prepare keeps an empty card and resolves proc title and mounts" do
    install_dashboard_stub
    open_conversation(@mount, "Ready", "Hello from the desk.")
    context = Struct.new(:actor, :team_mount).new(@viewer, @mount)

    filled = RecordingStudioMessages::MessagesOverview.prepare(
      context,
      { title: ->(ctx) { ctx.team_mount.parent_recording.recordable.name }, mounts: ->(ctx) { [ctx.team_mount] } }
    )
    empty = RecordingStudioMessages::MessagesOverview.prepare(@stranger, { mounts: [@mount] })

    assert_equal :content, filled.state
    assert_equal @root.recordable.name, filled.data.title
    assert_equal ["Ready"], filled.data.entries.map { |entry| entry.group.recordable.title }
    assert_equal :content, empty.state
    assert_equal [], empty.data.entries
    html = render_component(RecordingStudioMessages::MessagesOverview.new(preparation: empty))
    assert_includes html, "No messages yet"
  end

  test "dashboard registration defaults to a half-width widget and does not hide empties" do
    refute defined?(RecordingStudioDashboard)
    assert_nil RecordingStudioMessages::MessagesOverview.register_dashboard_widget!

    install_dashboard_stub
    widget = RecordingStudioMessages::MessagesOverview.register_dashboard_widget!

    assert_equal :messages_overview, widget.id
    assert_equal RecordingStudioMessages::MessagesOverview, widget.component
    assert_equal 6, widget.attrs[:default_span]
    assert_equal [6, 12], widget.attrs[:supported_spans]
    assert_equal :lazy, widget.attrs[:loading]
    assert_equal %i[title mine mounts limit], widget.attrs[:options]
    assert_nil widget.attrs[:empty]
    assert_nil RecordingStudioMessages::MessagesOverview.register_dashboard_widget!
  end

  test "untitled overview rows keep a flat query count as the list grows" do
    2.times { |index| untitled_conversation(@mount, "Short #{index}") }
    render_overview(actor: @viewer, mounts: [@mount], mine: false, limit: 10)
    small = query_count { render_overview(actor: @viewer, mounts: [@mount], mine: false, limit: 10) }

    4.times { |index| untitled_conversation(@mount, "Long #{index}") }
    large = query_count { render_overview(actor: @viewer, mounts: [@mount], mine: false, limit: 10) }

    assert_equal small, large
    assert_operator small, :>, 0
  end

  test "visible rows and the unread total each use one query" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.")
    open_conversation(empty_inbox_mount, "Personal note", "Only in my messages.")
    render_overview(actor: @viewer, mounts: [@mount])

    sql = capture_sql { render_overview(actor: @viewer, mounts: [@mount]) }
    limited = sql.select { |query| query.match?(/UNION/i) && query.match?(/LIMIT/i) }

    assert_equal 1, limited.size
    assert_match(/last_message_at/i, limited.first)
    assert_equal 1, sql.count { |query| query.match?(/COUNT\(DISTINCT/i) }
    refute_match(/SELECT 1 AS one/i, sql.join("\n"))
  end

  test "a mount without a label uses the message center title" do
    open_conversation(@mount, "Desk notes", "The quieter crop is in.")

    html = render_overview(actor: @viewer, mounts: [@mount], mine: false)

    assert_includes html, "#{@root.recordable.name}: The quieter crop is in."
  end

  test "existing mine and mount cards still render their own inboxes" do
    group = open_conversation(@mount, "Desk notes", "The quieter crop is in.")

    mine = render_component(RecordingStudioMessages::InboxCard.new(actor: @viewer, title: "My messages", mine: true))
    mount_card = render_component(
      RecordingStudioMessages::InboxCard.new(actor: @viewer, title: "Team inbox", mount: @mount)
    )

    assert_includes mine, "data-inbox-card=\"mine\""
    assert_includes mine, recording_studio_messages_path(:my_messages_path)
    assert_includes mount_card, "data-inbox-card=\"mount\""
    assert_includes mount_card, recording_studio_messages_path(:message_group_path, group)
    assert_equal "", render_component(
      RecordingStudioMessages::InboxCard.new(actor: @stranger, title: "My messages", mine: true)
    ).strip
  end

  private

  def support_mount
    workspace = Workspace.create!(name: "Overview #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(workspace, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @owner)
    raise result.error if result.failure?

    @root.ensure_message_mount("support", actor: @owner)
  end

  def empty_inbox_mount
    mailbox = Mailbox.create!(name: "Empty mailbox #{SecureRandom.hex(4)}")
    mailbox_recording = RecordingStudio.record!(
      action: "created", recordable: mailbox, root_recording: @root, parent_recording: @root, actor: @owner
    ).recording
    mailbox_recording.ensure_message_mount("inbox", actor: @owner)
  end

  def foreign_mount
    workspace = Workspace.create!(name: "Foreign #{SecureRandom.hex(4)}")
    root = RecordingStudio.create_root_recording!(workspace, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    root.ensure_message_mount("support", actor: @owner)
  end

  def grant_view!(recording, actor)
    result = RecordingStudioAccessible.grant_access(recording:, actor:, role: :view, manager_actor: @owner)
    raise result.error if result.failure?
  end

  def placeholder_group(mount, title)
    Current.actor = @owner
    group = RecordingStudioMessages.create_group(mount, title: title, actor: @owner)
    grant_view!(group, @viewer)
    group
  end

  def open_conversation(mount, title, body)
    group = hidden_conversation(mount, title, body)
    grant_view!(group, @viewer)
    group
  end

  def untitled_conversation(mount, body)
    Current.actor = @owner
    group = RecordingStudioMessages.create_group(mount, title: nil, actor: @owner)
    grant_view!(group, @viewer)
    RecordingStudioMessages.send_message(group_recording: group, body:, actor: @owner, notify: false)
    group
  end

  def hidden_conversation(mount, title, body)
    Current.actor = @owner
    group = RecordingStudioMessages.create_group(mount, title: title, actor: @owner)
    RecordingStudioMessages.send_message(group_recording: group, body: body, actor: @owner, notify: false)
    group
  end

  def render_overview(...)
    render_component(RecordingStudioMessages::MessagesOverview.new(...))
  end

  def render_component(component)
    controller = HomeController.new
    controller.request = ActionDispatch::TestRequest.create
    controller.response = ActionDispatch::TestResponse.new
    controller.view_context.render(component)
  end

  def recording_studio_messages_path(helper, *args)
    controller = HomeController.new
    controller.request = ActionDispatch::TestRequest.create
    controller.response = ActionDispatch::TestResponse.new
    controller.view_context.recording_studio_messages.public_send(helper, *args)
  end

  def row_href(fragment, name)
    fragment.css("a").find { |link| link.text.include?(name) }["href"]
  end

  def query_count
    count = 0
    callback = lambda do |*_args, payload|
      name = payload[:name].to_s
      next unless name.end_with?(" Load")
      next if name.include?("SCHEMA")
      next if name == "CACHE"

      count += 1
    end
    ActiveRecord::Base.uncached do
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    end
    count
  end

  def capture_sql
    queries = []
    callback = lambda do |*_args, payload|
      queries << payload[:sql].to_s unless payload[:name].to_s == "SCHEMA"
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    queries
  end

  def install_dashboard_stub
    return if defined?(RecordingStudioDashboard)

    stub = Module.new
    stub.const_set(:Preparation, Class.new do
      attr_reader :state, :data

      def self.empty
        new(:empty, nil)
      end

      def self.content(data)
        new(:content, data)
      end

      def initialize(state, data)
        @state = state
        @data = data
      end
    end)
    registry_class = Class.new do
      def initialize
        @widgets = {}
      end

      def add(id, component, attrs)
        @widgets[id] = Struct.new(:id, :component, :attrs).new(id, component, attrs)
      end

      def widget(id)
        @widgets.fetch(id.to_sym)
      end
    end
    stub.const_set(:Registry, registry_class)
    stub.define_singleton_method(:registry) { @registry ||= const_get(:Registry).new }
    stub.define_singleton_method(:register_widget) { |id, component:, **attrs| registry.add(id, component, attrs) }
    Object.const_set(:RecordingStudioDashboard, stub)
    @dashboard_stub_installed = true
  end

  def remove_dashboard_stub
    return unless @dashboard_stub_installed && defined?(RecordingStudioDashboard)

    Object.send(:remove_const, :RecordingStudioDashboard)
    @dashboard_stub_installed = false
  end
end
