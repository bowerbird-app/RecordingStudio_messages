# frozen_string_literal: true

require "test_helper"
require "recording_studio_api"

class McpCopyTest < Minitest::Test
  PRESS_CENTER_WITHOUT_START = %i[
    list_conversations read_thread send_message rename_group mark_read unread_count
  ].freeze

  MESSAGE_GROUP_WITHOUT_START =
    "A MessageGroup is one conversation. People and agents join it as members. " \
    "Lines sit under the conversation. Use the list to get a conversation id. " \
    "Send a reply into an existing conversation."

  ACCESS_PHRASES = [
    "Accessible",
    "Needs view",
    "Needs edit",
    "including access inherited",
    ":edit",
    "Access "
  ].freeze

  class FakeMcp
    attr_reader :tools, :types

    def initialize
      @tools = {}
      @types = []
    end

    def register_tool(**registration)
      @tools[registration.fetch(:name)] = registration
    end

    def register_type(**registration)
      @types << registration
    end
  end

  def test_register_is_a_no_op_when_mcp_is_not_loaded
    RecordingStudioMessages::McpCopy.stub(:mcp, nil) do
      refute RecordingStudioMessages::McpCopy.mcp_available?
      assert_nil RecordingStudioMessages::McpCopy.register!
    end
  end

  def test_register_is_a_no_op_when_register_tool_is_missing
    RecordingStudioMessages::McpCopy.stub(:mcp, Object.new) do
      refute RecordingStudioMessages::McpCopy.mcp_available?
      assert_nil RecordingStudioMessages::McpCopy.register!
    end
  end

  def test_press_center_tools_use_live_endpoint_names_and_the_press_center_messages_group
    fake = FakeMcp.new
    at = unique_at
    place_press_center(at)
    place_support("#{at}s")

    RecordingStudioMessages::McpCopy.stub(:mcp, fake) do
      RecordingStudioMessages::McpCopy.register!
    end

    names = RecordingStudioMessages::McpCopy.tool_names(api: :public).select { |name| name.start_with?("#{at}_") }
    expected = %W[
      #{at}_list_conversations
      #{at}_start_conversation
      #{at}_read_messages
      #{at}_reply_message
      #{at}_rename_conversation
      #{at}_mark_read
      #{at}_unread_count
      #{at}_contact
    ]
    assert_equal expected, names
    names.each { |name| assert fake.tools.key?(name), "missing registered tool #{name}" }

    assert_list_tool fake.tools.fetch("#{at}_list_conversations"), at
    fake.tools.each_value { |tool| refute_access_wording tool[:description] }
    refute_includes RecordingStudioMessages::McpCopy.tool_names(api: :public), "#{at}s_reply"
    refute fake.tools.key?("#{at}s_list_requests")
    refute fake.tools.key?("#{at}s_open_request")
    refute_includes RecordingStudioMessages::McpCopy.tool_names, "support_reply"
    assert_registered_types fake.types
  end

  def test_tool_names_follow_the_api_the_host_placed
    skip "operations API is not configured" unless named_api?("operations")

    fake = FakeMcp.new
    at = unique_at
    place_press_center(at, api: :operations)
    RecordingStudioMessages::McpCopy.stub(:mcp, fake) do
      RecordingStudioMessages::McpCopy.register!
    end

    name = "#{at}_list_conversations"
    assert_includes RecordingStudioMessages::McpCopy.tool_names(api: :operations), name
    refute_includes RecordingStudioMessages::McpCopy.tool_names(api: :public), name
    assert fake.tools.key?(name)
  end

  def test_mcp_fills_add_missing_mount_and_leave_api_access_wording_off
    at = unique_at
    place_press_center(at)
    names = {
      list_conversations: "#{at}_list_conversations",
      create_group: "#{at}_start_conversation",
      read_thread: "#{at}_read_messages"
    }
    listed = RecordingStudioApi.registered_endpoint(:"#{at}_list_conversations")
    sent = RecordingStudioApi.registered_endpoint(:"#{at}_reply_message")
    copy = RecordingStudioMessages::McpCopy::ActionDescriptions.copy_for(:list_conversations, names)
    send_copy = RecordingStudioMessages::McpCopy::ActionDescriptions.copy_for(:send_message, names)

    assert_equal RecordingStudioMessages::Api::ToolDescriptions::LIST, listed.openapi.fetch(:description)
    refute_equal copy.fetch(:description), listed.openapi.fetch(:description)
    assert_equal RecordingStudioMessages::Api::ToolDescriptions::SEND, sent.openapi.fetch(:description)
    assert_includes send_copy.fetch(:description), "#{at}_list_conversations"
    assert_includes send_copy.fetch(:description), "#{at}_start_conversation"
    assert_equal send_with_start("#{at}_list_conversations", "#{at}_start_conversation"),
                 send_copy.fetch(:description)
    assert_equal RecordingStudioMessages::McpCopy::TypeDescriptions::MESSAGE_GROUP,
                 RecordingStudioMessages::McpCopy::TypeDescriptions.message_group(names)
    refute_access_wording copy.fetch(:description)
    refute_access_wording send_copy.fetch(:description)
  end

  def test_mcp_copy_omits_start_wording_when_create_group_is_not_placed
    at = unique_at
    place_press_center(at, actions: PRESS_CENTER_WITHOUT_START)
    names = {
      list_conversations: "#{at}_list_conversations",
      read_thread: "#{at}_read_messages"
    }
    send_copy = RecordingStudioMessages::McpCopy::ActionDescriptions.copy_for(:send_message, names)
    group = RecordingStudioMessages::McpCopy::TypeDescriptions.message_group(names)

    assert_equal send_without_start("#{at}_list_conversations"), send_copy.fetch(:description)
    refute_includes send_copy.fetch(:description), "Use "
    refute_includes send_copy.fetch(:description), "start_conversation"
    refute_includes send_copy.fetch(:description), RecordingStudioMessages::Api::ToolDescriptions::START_REF
    assert_equal MESSAGE_GROUP_WITHOUT_START, group
    refute_includes group, "or start one with"
    refute_includes group, RecordingStudioMessages::Api::ToolDescriptions::START_REF
    refute_access_wording send_copy.fetch(:description)
    refute_access_wording group
  end

  def test_register_omits_start_wording_when_create_group_is_not_placed
    fake = FakeMcp.new
    at = unique_at
    place_press_center(at, actions: PRESS_CENTER_WITHOUT_START)

    RecordingStudioMessages::McpCopy.stub(:mcp, fake) do
      RecordingStudioMessages::McpCopy.register!
    end

    send_tool = fake.tools.fetch("#{at}_reply_message")

    refute fake.tools.key?("#{at}_start_conversation")
    assert_equal send_without_start("#{at}_list_conversations"), send_tool.fetch(:description)
  end

  def test_register_types_follow_create_group_in_press_center_names
    fake = FakeMcp.new
    without_start = { list_conversations: "desk_list_conversations" }
    with_start = without_start.merge(create_group: "desk_start_conversation")

    RecordingStudioMessages::McpCopy.stub(:mcp, fake) do
      RecordingStudioMessages::McpCopy.stub(:press_center_names, without_start) do
        RecordingStudioMessages::McpCopy.register_types
      end
    end
    group = fake.types.find { |entry| entry[:type] == RecordingStudioMessages::MESSAGE_GROUP_TYPE }
    assert_equal MESSAGE_GROUP_WITHOUT_START, group.fetch(:description)

    fake.types.clear
    RecordingStudioMessages::McpCopy.stub(:mcp, fake) do
      RecordingStudioMessages::McpCopy.stub(:press_center_names, with_start) do
        RecordingStudioMessages::McpCopy.register_types
      end
    end
    group = fake.types.find { |entry| entry[:type] == RecordingStudioMessages::MESSAGE_GROUP_TYPE }
    assert_equal RecordingStudioMessages::McpCopy::TypeDescriptions::MESSAGE_GROUP, group.fetch(:description)
  end

  def test_register_does_not_place_support_tools
    fake = FakeMcp.new
    at = unique_at
    place_support(at)
    RecordingStudioMessages::McpCopy.stub(:mcp, fake) do
      RecordingStudioMessages::McpCopy.register!
    end

    refute fake.tools.key?("#{at}_reply")
    refute fake.tools.key?("#{at}_list_requests")
    refute fake.tools.key?("support_reply")
  end

  def test_my_messages_tools_use_fixed_names
    fake = FakeMcp.new
    place_my_messages
    RecordingStudioMessages::McpCopy.stub(:mcp, fake) do
      RecordingStudioMessages::McpCopy.register!
    end

    expected = %w[
      list_my_messages
      read_my_messages
      send_my_message
      mark_my_message_read
      count_unread_my_messages
    ]
    names = RecordingStudioMessages::McpCopy.tool_names(api: :public)
    expected.each do |name|
      assert_includes names, name
      assert fake.tools.key?(name), "missing registered tool #{name}"
      refute_access_wording fake.tools.fetch(name).fetch(:description)
    end

    listed = fake.tools.fetch("list_my_messages")
    assert_equal :list_my_messages, listed[:endpoint]
    assert_equal "List my messages", listed[:title]
    assert_equal RecordingStudioMessages::MESSAGE_GROUP_TYPE, listed[:type]
    assert_includes listed[:description], "after_id"
    assert_equal "Reply in my messages", fake.tools.fetch("send_my_message").fetch(:title)
    assert_equal "Count unread my messages", fake.tools.fetch("count_unread_my_messages").fetch(:title)
    refute_includes names, "my_messages_list_my_messages"
  end

  def test_placed_title_overrides_reach_mcp_tools
    fake = FakeMcp.new
    at = unique_at
    place_press_center(
      at,
      titles: {
        contact: "Send a Message",
        list_conversations: "List messages",
        rename_group: "Rename Message Label",
        mark_read: "Mark Message as Read",
        unread_count: "Count unread messages"
      }
    )

    RecordingStudioMessages::McpCopy.stub(:mcp, fake) do
      RecordingStudioMessages::McpCopy.register!
    end

    listed = fake.tools.fetch("#{at}_list_conversations")
    assert_equal "List messages", listed[:title]
    assert_equal :"#{at}_list_conversations", listed[:endpoint]
    assert_equal "Rename Message Label", fake.tools.fetch("#{at}_rename_conversation").fetch(:title)
    assert_equal "Mark Message as Read", fake.tools.fetch("#{at}_mark_read").fetch(:title)
    assert_equal "Count unread messages", fake.tools.fetch("#{at}_unread_count").fetch(:title)
    assert_equal "Send a Message", fake.tools.fetch("#{at}_contact").fetch(:title)
    assert_equal "Reply to message", fake.tools.fetch("#{at}_reply_message").fetch(:title)
    assert_equal "Start conversation", fake.tools.fetch("#{at}_start_conversation").fetch(:title)
  end

  private

  def assert_list_tool(tool, at)
    missing_mount = RecordingStudioMessages::Api::ToolDescriptions::MISSING_MOUNT.strip

    assert_equal :"#{at}_list_conversations", tool[:endpoint]
    assert_equal "Mailbox", tool[:type]
    assert_equal "List conversations", tool[:title]
    assert_includes tool[:description], missing_mount
    refute_includes tool[:description], "Create the press center first"
    refute_access_wording tool[:description]
  end

  def assert_registered_types(types)
    type_names = types.map { |entry| entry[:type] }
    assert_includes type_names, RecordingStudioMessages::MESSAGE_TYPE
    assert_includes type_names, RecordingStudioMessages::MESSAGE_GROUP_TYPE
    assert_includes type_names, RecordingStudioMessages::MESSAGE_MOUNT_TYPE
    types.each do |entry|
      refute_access_wording entry[:description]
      refute_includes entry[:description], "Create the parent first"
      refute_includes entry[:description], "Message center not found"
    end
    mount = types.find { |entry| entry[:type] == RecordingStudioMessages::MESSAGE_MOUNT_TYPE }
    assert_includes mount[:description], "show-only"
  end

  def refute_access_wording(text)
    ACCESS_PHRASES.each { |phrase| refute_includes text, phrase }
  end

  def named_api?(name)
    RecordingStudioApi.configuration.api_names.map(&:to_s).include?(name.to_s)
  end

  def place_press_center(at, api: :public, actions: nil, titles: {})
    kwargs = {
      api:,
      at:,
      mount: { recordable_type: "Mailbox", key: :inbox },
      preset: :press_center,
      titles:
    }
    kwargs[:actions] = actions if actions
    RecordingStudioMessages::Api.place(**kwargs)
  end

  def send_with_start(list, start)
    "Reply in a conversation on this press center. Pass the press center id. " \
      "Pass conversation_id from #{list}. Pass body, or references to attach a recording. " \
      "The id comes from this press center's list, not from list_my_messages. " \
      "This does not start a new conversation. Use #{start} to start one. " \
      "#{RecordingStudioMessages::Api::ToolDescriptions::MISSING_MOUNT}" \
      "Returns the new message."
  end

  def send_without_start(list)
    "Reply in a conversation on this press center. Pass the press center id. " \
      "Pass conversation_id from #{list}. Pass body, or references to attach a recording. " \
      "The id comes from this press center's list, not from list_my_messages. " \
      "This does not start a new conversation. " \
      "#{RecordingStudioMessages::Api::ToolDescriptions::MISSING_MOUNT}" \
      "Returns the new message."
  end

  def place_support(at)
    RecordingStudioMessages::Api.place(api: :public, at:, mount: -> {}, preset: :support)
  end

  def place_my_messages
    RecordingStudioMessages::Api.place(api: :public, at: :my_messages, preset: :my_messages)
  end

  def unique_at
    "t#{SecureRandom.hex(4)}"
  end
end
