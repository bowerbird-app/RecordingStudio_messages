# frozen_string_literal: true

require "test_helper"

class ConversationSwitchTest < Minitest::Test
  def test_split_view_wires_instant_row_feedback
    center = read_app("app/views/recording_studio_messages/message_groups/_message_center.html.erb")
    frame = read_app("app/views/recording_studio_messages/message_groups/_panel_frame.html.erb")
    script = read_app("app/javascript/recording_studio_messages/controllers/conversation_switch_controller.js")
    groups = read_app("app/controllers/recording_studio_messages/message_groups_controller.rb")
    mine = read_app("app/controllers/recording_studio_messages/my_messages_controller.rb")
    application = read_app("app/controllers/recording_studio_messages/application_controller.rb")
    stream = read_app("app/views/recording_studio_messages/my_messages/show.turbo_stream.erb")
    style = File.expand_path(
      "../app/views/recording_studio_messages/message_groups/_conversation_switch_style.html.erb",
      __dir__
    )

    assert_includes center, 'data-controller="recording-studio-messages--conversation-switch"'
    refute_includes center, "conversation_switch_style"
    refute_includes center, "<style>"
    refute_includes center, "display: none"
    refute File.exist?(style)
    assert_includes frame, 'class="relative block h-full min-h-0"'
    assert_includes frame, 'class: "block h-full min-h-0"'
    assert frame.index("messages-panel-loading") < frame.index("turbo_frame_tag")
    assert_includes frame, "messages-panel-loading pointer-events-none absolute inset-0 z-10 hidden"
    assert_includes frame, "FlatPack::Spinner::Component"
    assert_includes script, '[data-flat-pack--chat-layout-target="sidebar"]'
    assert_includes script, 'getAttribute("data-turbo-frame") === PANEL_ID'
    assert_includes script, "a.flat-pack-list-item-link"
    assert_includes script, 'link.setAttribute("aria-current", "page")'
    assert_includes script, "data-flat-pack--list-selectable-active-class-value"
    assert_includes script, "activeClassValue"
    refute_includes script, "--list-item-active-background-color"
    refute_includes script, "--radius-sm"
    assert_includes script, 'setAttribute("aria-busy", "true")'
    assert_includes script, 'classList.remove("hidden")'
    assert_includes script, 'classList.add("hidden")'
    assert_includes script, "opacity-45"
    assert_includes script, "try {"
    assert_includes script, "finally {"
    assert_includes script, "pendingSwitchId"
    assert_includes script, "latestSwitchId"
    assert_includes script, "inflightSwitchId"
    assert_includes script, "turbo:frame-load"
    assert_includes script, "turbo:frame-missing"
    assert_includes script, "turbo:fetch-request-error"
    assert_includes script, "turbo:before-stream-render"
    assert_includes script, "turbo:before-cache"
    assert_includes script, "messages-message-center-panel"
    refute_includes script, "event.defaultPrevented"
    assert_includes script, "event.button !== 0"
    assert_includes script, "event.metaKey"
    assert_includes script, "event.ctrlKey"
    assert_includes script, "event.shiftKey"
    assert_includes script, "event.altKey"
    assert_includes script, 'link.target === "_blank"'
    assert_includes script, 'link.hasAttribute("download")'
    assert_includes script, "switchId < this.latestSwitchId"
    assert_includes script, "event.preventDefault()"
    assert_includes script, ":scope > .messages-panel-loading"
    refute_includes stream, "messages-panel-loading"
    assert_includes groups, "mark_open_conversation_read"
    assert_includes mine, "mark_open_conversation_read"
    assert_includes application, "authorized: true"
  end

  def test_delayed_older_stream_still_resolves_after_newer_row_clears_loading
    script = read_app("app/javascript/recording_studio_messages/controllers/conversation_switch_controller.js")
    clear_loading = script[/clearLoading\(\) \{.*?\n  \}/m]
    disconnect = script[/disconnect\(\) \{.*?\n  \}/m]

    refute_nil clear_loading
    refute_nil disconnect
    refute_includes clear_loading, "this.switchIdByUrl"
    refute_includes clear_loading, "this.streamSwitchIds"
    assert_includes disconnect, "this.switchIdByUrl = new Map()"
    assert_includes disconnect, "this.streamSwitchIds = []"
    assert_includes script, "const switchId = this.switchIdForUrl(fetchResponse?.response?.url)"
    assert_includes script, "if (switchId == null) return"
    assert_includes script, "if (switchId != null && switchId < this.latestSwitchId)"
    assert_includes script, "event.preventDefault()"
  end

  private

  def read_app(path)
    File.read(File.expand_path("../#{path}", __dir__))
  end
end
