# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

module MessagesListToolbarOverrides
  def messages_list_toolbar(mount:, actor:)
    override = MessagesListToolbarOverrides.current[:toolbar]
    return override.call(mount: mount, actor: actor) if override
    return if MessagesListToolbarOverrides.current.key?(:toolbar)

    super
  end

  def messages_list_header_title(mount:, actor:)
    override = MessagesListToolbarOverrides.current[:title]
    return override.call(mount: mount, actor: actor) if override
    return if MessagesListToolbarOverrides.current.key?(:title)

    super
  end

  def self.current
    Thread.current[:messages_list_toolbar_overrides] ||= {}
  end

  def self.with_overrides(toolbar: :keep, title: :keep)
    previous = current.dup
    current[:toolbar] = toolbar unless toolbar == :keep
    current[:title] = title unless title == :keep
    yield
  ensure
    Thread.current[:messages_list_toolbar_overrides] = previous
  end
end

DummyMessagesListHelper.prepend(MessagesListToolbarOverrides) unless
  DummyMessagesListHelper.ancestors.include?(MessagesListToolbarOverrides)

class ListToolbarHooksTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @customer = User.find_by!(email: "casey@example.com")
    @mount = DummyCatalog.support_mount_recording
    sign_in @staff
  end

  test "engine list toolbar hook returns nothing" do
    helper = Object.new.extend(RecordingStudioMessages::InboxHelper)

    assert_nil helper.messages_list_toolbar(mount: @mount, actor: @staff)
    assert_nil helper.messages_list_toolbar(mount: nil, actor: @staff)
    assert_equal helper.messages_inbox_title(@mount),
                 helper.messages_list_header_title(mount: @mount, actor: @staff)
    assert_equal "My messages", helper.messages_list_header_title(mount: nil, actor: @staff)
    assert_nil helper.messages_list_header_title(mount: @mount, actor: nil)
  end

  test "dummy host leaves the list toolbar empty and titles the support, inbox, and my messages headers" do
    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_select "#dummy-list-toolbar", count: 0
    assert_select "button[aria-label=?]", "New message"
    assert_select "a[aria-label=?]", "Show unread only"
    assert_select "h1", count: 0
    assert_list_header "Staff message center"
    assert_includes response.body, %(document.title = #{DummyCatalog.studio_workspace.name.to_json})

    get recording_studio_messages.message_groups_path(mount_id: DummyCatalog.inbox_mount_recording.id)
    assert_response :success
    assert_select "#dummy-list-toolbar", count: 0
    assert_select "h1", count: 0
    assert_list_header "Inbox"

    get recording_studio_messages.my_messages_path
    assert_response :success
    assert_select "#dummy-list-toolbar", count: 0
    assert_select "a[aria-label=?]", "Show unread only"
    assert_select "h1", count: 0
    assert_list_header "My messages"
  end

  test "overridden list toolbar receives the mount and actor and renders beside the unread toggle" do
    seen = []
    MessagesListToolbarOverrides.with_overrides(
      toolbar: lambda { |mount:, actor:|
        seen << [mount, actor]
        %(<span id="messages-list-toolbar">hook-list</span>).html_safe
      }
    ) do
      get recording_studio_messages.message_groups_path(mount_id: @mount.id)
    end

    assert_equal [[@mount, @staff]], seen
    assert_select "#messages-list-toolbar", text: "hook-list"
    assert_select "a[aria-label=?]", "Show unread only"
    html = response.body
    assert_operator html.index("Show unread only"), :<, html.index("messages-list-toolbar")
  end

  test "my messages calls the hook with a blank mount" do
    seen = []
    MessagesListToolbarOverrides.with_overrides(
      toolbar: lambda { |mount:, actor:|
        seen << [mount, actor]
        %(<span id="messages-list-toolbar">hook-list</span>).html_safe
      }
    ) do
      get recording_studio_messages.my_messages_path
    end

    assert_equal [[nil, @staff]], seen
    assert_select "#messages-list-toolbar", text: "hook-list"
  end

  test "list header shows the center title, a host override, and a blank title when the hook returns nil" do
    long_title = "Staff message center for the whole studio team and overflow"

    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_list_header "Staff message center"
    refute_select "[data-flat-pack--chat-layout-target='sidebar'] h2",
                  text: DummyCatalog.studio_workspace.name
    refute_select "[data-flat-pack--chat-layout-target='panel'] h2",
                  text: DummyCatalog.studio_workspace.name
    assert_select "h1", count: 0
    assert_select "a[aria-label=?]", "Show unread only"

    seen = []
    MessagesListToolbarOverrides.with_overrides(
      title: lambda { |mount:, actor:|
        seen << [mount, actor]
        long_title
      }
    ) do
      get recording_studio_messages.message_groups_path(mount_id: @mount.id)
    end

    assert_equal [[@mount, @staff]], seen
    assert_list_header long_title
    refute_select "[data-flat-pack--chat-layout-target='panel'] h2", text: long_title

    MessagesListToolbarOverrides.with_overrides(title: ->(**) { nil }) do
      get recording_studio_messages.message_groups_path(mount_id: @mount.id)
    end

    assert_select "[data-flat-pack--chat-layout-target='sidebar'] h2", text: ""
  end

  private

  def assert_list_header(title)
    assert_select "[data-flat-pack--chat-layout-target='sidebar'] h2 span.truncate[title=?]", title, text: title
    assert_select "[data-flat-pack--chat-layout-target='sidebar'] h2 span.min-w-0", text: title
  end
end
