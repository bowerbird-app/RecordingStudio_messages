# frozen_string_literal: true

require "test_helper"

class InboxCardTest < ActiveSupport::TestCase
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
    @stranger = User.create!(
      email: "stranger-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Stranger"
    )
    Current.actor = @owner
    @mount = support_mount
  end

  teardown do
    Current.actor = @previous_actor
    remove_dashboard_stub
  end

  test "mine and mount cards render titles, previews, and inbox links" do
    group = open_conversation(@mount, "Desk notes", "The quieter crop is in.")

    mine = render_card(actor: @viewer, title: "My messages", mine: true)
    mount_card = render_card(actor: @viewer, title: "Team inbox", mount: @mount)

    assert_includes mine, "My messages"
    assert_includes mine, "Desk notes"
    assert_includes mine, "The quieter crop is in."
    refute_includes mine, "See all"
    refute_includes mine, 'data-fp-card-part="footer"'
    assert_includes mine, "data-inbox-card=\"mine\""
    mine_link = Nokogiri::HTML.fragment(mine).at_css("h2 a")
    assert_equal "My messages", mine_link.text.strip
    assert_equal "/recording_studio_messages/my_messages", mine_link["href"]
    assert_equal "_top", mine_link["data-turbo-frame"]

    assert_includes mount_card, "Team inbox"
    assert_includes mount_card, "Desk notes"
    assert_includes mount_card, "The quieter crop is in."
    refute_includes mount_card, "See all"
    refute_includes mount_card, 'data-fp-card-part="footer"'
    assert_includes mount_card, "data-inbox-card=\"mount\""
    assert_includes mount_card, "/recording_studio_messages/message_groups/#{group.id}"
    mount_link = Nokogiri::HTML.fragment(mount_card).at_css("h2 a")
    assert_equal "Team inbox", mount_link.text.strip
    assert_equal "/recording_studio_messages/message_groups?mount_id=#{@mount.id}", mount_link["href"]
    assert_equal "_top", mount_link["data-turbo-frame"]
  end

  test "an empty source renders nothing" do
    open_conversation(@mount, "Kept", "Still here.")

    html = render_card(actor: @viewer, title: "Team inbox", mount: empty_inbox_mount)

    assert_equal "", html.strip
    refute_includes html, "Team inbox"
    refute_includes html, "Kept"
  end

  test "a message center with only an empty placeholder stays hidden" do
    install_dashboard_stub
    placeholder = placeholder_group(@mount, "Press draft")
    context = Struct.new(:actor, :team_mount).new(@viewer, @mount)
    prepared = RecordingStudioMessages::InboxCard.prepare(
      context,
      { title: "Team inbox", mount: ->(ctx) { ctx.team_mount } }
    )

    assert_equal :empty, prepared.state
    assert_equal "", render_card(actor: @viewer, title: "Team inbox", mount: @mount).strip
    assert_nil placeholder.recordable.reload.last_message_at
    assert RecordingStudio::Recording.unscoped.kept.exists?(placeholder.id)
  end

  test "mine stays hidden when every conversation is empty" do
    install_dashboard_stub
    placeholder_group(@mount, "Empty one")
    placeholder_group(@mount, "Empty two")
    prepared = RecordingStudioMessages::InboxCard.prepare(@viewer, { title: "My messages", mine: true })

    assert_equal :empty, prepared.state
    assert_equal "", render_card(actor: @viewer, title: "My messages", mine: true).strip
  end

  test "a message shows that row and skips empty placeholders" do
    install_dashboard_stub
    open_conversation(@mount, "Ready", "The stills are in.")
    placeholder_group(@mount, "Press draft")
    placeholder_group(@mount, "Another draft")
    context = Struct.new(:actor, :team_mount).new(@viewer, @mount)

    mount_card = RecordingStudioMessages::InboxCard.prepare(
      context,
      { title: "Team inbox", mount: ->(ctx) { ctx.team_mount } }
    )
    mine = RecordingStudioMessages::InboxCard.prepare(@viewer, { title: "My messages", mine: true })

    assert_equal :content, mount_card.state
    assert_equal ["Ready"], titles_for(mount_card.data)
    assert_equal 1, mount_card.data.unread_count
    assert_equal :content, mine.state
    assert_equal ["Ready"], titles_for(mine.data)
    assert_equal 1, mine.data.unread_count

    html = render_card(actor: @viewer, title: "Team inbox", mount: @mount, limit: 1)
    assert_includes html, "Ready"
    assert_includes html, "The stills are in."
    refute_includes html, "Press draft"
    refute_includes html, "Another draft"

    mine_html = render_card(actor: @viewer, title: "My messages", mine: true)
    assert_includes mine_html, "Ready"
    refute_includes mine_html, "Press draft"
  end

  test "an actor without access sees no card and no conversation text" do
    open_conversation(@mount, "Private desk", "Do not leak this line.")

    mine = render_card(actor: @stranger, title: "My messages", mine: true)
    mount_card = render_card(actor: @stranger, title: "Team inbox", mount: @mount)

    assert_equal "", mine.strip
    assert_equal "", mount_card.strip
    [mine, mount_card].each do |html|
      refute_includes html, "My messages"
      refute_includes html, "Team inbox"
      refute_includes html, "Private desk"
      refute_includes html, "Do not leak this line."
    end
  end

  test "the unread badge counts the source, not only the preview" do
    first, = Array.new(3) { |index| open_conversation(@mount, "Note #{index}", "Line #{index}") }
    RecordingStudioMessages.mark_read(group_recording: first, actor: @viewer)

    html = render_card(actor: @viewer, title: "My messages", mine: true, limit: 1)

    assert_equal 2, RecordingStudioMessages.unread_count(actor: @viewer)
    assert_includes html, ">2<"
    assert_equal 1, html.scan(/Note \d/).uniq.size
  end

  test "rendering more conversations does not add queries" do
    2.times { |index| open_conversation(@mount, "Flat #{index}", "Body #{index}") }
    render_card(actor: @viewer, title: "My messages", mine: true)
    small = query_count { render_card(actor: @viewer, title: "My messages", mine: true) }

    3.times { |index| open_conversation(@mount, "More #{index}", "Extra #{index}") }
    large = query_count { render_card(actor: @viewer, title: "My messages", mine: true) }

    assert_equal small, large
    assert_operator small, :>, 0
  end

  test "mount inbox query count stays constant as rows grow" do
    2.times { |index| open_conversation(@mount, "Short #{index}", "Short body #{index}") }
    render_card(actor: @viewer, title: "Team inbox", mount: @mount, limit: 10)
    small = nil
    small_html = nil
    ActiveRecord::Base.uncached do
      small = query_count do
        small_html = render_card(actor: @viewer, title: "Team inbox", mount: @mount, limit: 10)
      end
    end

    8.times { |index| open_conversation(@mount, "Long #{index}", "Long body #{index}") }
    large = nil
    large_html = nil
    ActiveRecord::Base.uncached do
      large = query_count do
        large_html = render_card(actor: @viewer, title: "Team inbox", mount: @mount, limit: 10)
      end
    end

    assert_equal 2, small_html.scan(/Short \d/).uniq.size
    assert_equal 10, large_html.scan(/(?:Short|Long) \d/).uniq.size
    assert_includes small_html, "Owner"
    assert_includes large_html, "Owner"
    assert_includes small_html, "Short body 0"
    assert_includes large_html, "Long body 0"
    assert_equal small, large
    assert_operator small, :>, 0
  end

  test "dashboard prepare hides an empty source and publishes a visible one" do
    install_dashboard_stub
    empty = RecordingStudioMessages::InboxCard.prepare(@viewer, { title: "My messages", mine: true })
    assert_equal :empty, empty.state

    open_conversation(@mount, "Ready", "Hello from the desk.")
    context = Struct.new(:actor, :team_mount).new(@viewer, @mount)
    filled = RecordingStudioMessages::InboxCard.prepare(
      context,
      { title: "Team inbox", mount: ->(ctx) { ctx.team_mount } }
    )

    assert_equal :content, filled.state
    assert_equal "Team inbox", filled.data.title
    assert_equal ["Ready"], filled.data.groups.map { |group| group.recordable.title }
  end

  test "dashboard prepare resolves a proc title with the context" do
    install_dashboard_stub
    open_conversation(@mount, "Ready", "Hello from the desk.")
    context = Struct.new(:actor, :team_mount).new(@viewer, @mount)
    filled = RecordingStudioMessages::InboxCard.prepare(
      context,
      {
        title: ->(ctx) { ctx.team_mount.parent_recording.recordable.name },
        mount: ->(ctx) { ctx.team_mount }
      }
    )

    assert_equal :content, filled.state
    assert_equal @root.recordable.name, filled.data.title
  end

  test "a filled card does not run an exists query" do
    open_conversation(@mount, "Ready", "Hello from the desk.")

    sql = capture_sql { render_card(actor: @viewer, title: "My messages", mine: true) }

    refute_match(/SELECT 1 AS one/i, sql.join("\n"))
  end

  test "a mount badge counts every unread conversation in SQL" do
    first, = Array.new(3) { |index| open_conversation(@mount, "Note #{index}", "Line #{index}") }
    RecordingStudioMessages.mark_read(group_recording: first, actor: @viewer)

    html = nil
    sql = capture_sql do
      html = render_card(actor: @viewer, title: "Team inbox", mount: @mount, limit: 1)
    end

    assert_includes html, ">2<"
    assert_equal 1, html.scan(/Note \d/).uniq.size
    assert sql.any? { |query| query.match?(/COUNT\(/i) }
    refute_match(/SELECT 1 AS one/i, sql.join("\n"))
  end

  test "dashboard registration is skipped until the gem is loaded, then once" do
    refute defined?(RecordingStudioDashboard)
    assert_nil RecordingStudioMessages::InboxCard.register_dashboard_widget!

    install_dashboard_stub
    widget = RecordingStudioMessages::InboxCard.register_dashboard_widget!
    assert_equal :messages_inbox, widget.id
    assert_equal RecordingStudioMessages::InboxCard, widget.component
    assert_equal :hide, widget.attrs[:empty]
    assert_equal [6, 12], widget.attrs[:supported_spans]
    assert_nil RecordingStudioMessages::InboxCard.register_dashboard_widget!
  end

  private

  def support_mount
    workspace = Workspace.create!(name: "Inbox card #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(workspace, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @owner)
    raise result.error if result.failure?

    @root.ensure_message_mount("support", actor: @owner)
  end

  def empty_inbox_mount
    mailbox = Mailbox.create!(name: "Empty mailbox #{SecureRandom.hex(4)}")
    mailbox_recording = RecordingStudio.record!(
      action: "created",
      recordable: mailbox,
      root_recording: @root,
      parent_recording: @root,
      actor: @owner
    ).recording
    mailbox_recording.ensure_message_mount("inbox", actor: @owner)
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

  def titles_for(card)
    card.groups.map { |group| group.recordable.title }
  end

  def placeholder_group(mount, title)
    Current.actor = @owner
    group = RecordingStudioMessages.create_group(mount, title: title, actor: @owner)
    grant_view!(group, @viewer)
    group
  end

  def open_conversation(mount, title, body)
    Current.actor = @owner
    group = RecordingStudioMessages.create_group(mount, title: title, actor: @owner)
    grant_view!(group, @viewer)
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: body,
      actor: @owner,
      notify: false
    )
    group
  end

  def render_card(...)
    controller = HomeController.new
    controller.request = ActionDispatch::TestRequest.create
    controller.response = ActionDispatch::TestResponse.new
    controller.view_context.render(RecordingStudioMessages::InboxCard.new(...))
  end

  def capture_sql
    queries = []
    callback = lambda do |*_args, payload|
      queries << payload[:sql].to_s unless payload[:name].to_s == "SCHEMA"
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    queries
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
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    count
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
    stub.define_singleton_method(:register_widget) do |id, component:, **attrs|
      registry.add(id, component, attrs)
    end
    Object.const_set(:RecordingStudioDashboard, stub)
    @dashboard_stub_installed = true
  end

  def remove_dashboard_stub
    return unless @dashboard_stub_installed
    return unless defined?(RecordingStudioDashboard)

    Object.send(:remove_const, :RecordingStudioDashboard)
    @dashboard_stub_installed = false
  end
end
