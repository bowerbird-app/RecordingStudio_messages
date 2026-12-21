# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class MessageCentersPageTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @previous_actor = Current.actor
    @previous_copy = copy_settings
    @owner = user("Owner")
    @stranger = user("Stranger")
    Current.actor = @owner
    @workspace = Workspace.create!(name: "Picker #{SecureRandom.hex(3)}")
    @root = owned_root(@workspace)
    @mount = @root.ensure_message_mount("support", actor: @owner)
    mailbox = Mailbox.create!(name: "Picker mailbox")
    mailbox_recording = RecordingStudio.record!(
      action: "created",
      recordable: mailbox,
      root_recording: @root,
      parent_recording: @root,
      actor: @owner
    ).recording
    @inbox = mailbox_recording.ensure_message_mount("inbox", actor: @owner)
    @group = RecordingStudioMessages.create_group(@mount, title: "Needs a reply", actor: @owner)
    writer = user("Writer")
    grant!(@group, writer, :edit)
    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Still open",
      actor: writer,
      notify: false
    )
  end

  teardown do
    restore_copy(@previous_copy)
    Current.actor = @previous_actor
  end

  test "the page and the modal list the same centers" do
    sign_in @owner
    get root_path

    assert_response :success
    assert_picker_loading_state
    refute_select "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID} a[data-message-center]"
    assert_select "a[href=?][data-modal-id=?][data-message-center-picker=true]",
                  recording_studio_messages.message_centers_path,
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID
    assert_includes response.body, "preventDefault"
    assert_rendered_heroicon "chat-bubble-left-right", selector: "a[data-message-center-picker]"

    get_picker_frame
    modal = center_rows
    assert_danger_unread_badge "turbo-frame##{RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID}",
                               @mount.id.to_s

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_picker_history_back
    assert_equal modal, picker_center_rows
    assert_equal [ "my_messages", @inbox.id.to_s, @mount.id.to_s ], picker_center_rows.map(&:first)
    assert_includes picker_center_rows[0].last, "My Messages"
    assert_includes picker_center_rows[0].last, "Personal messages"
    assert_includes picker_center_rows[1].last, "Picker mailbox"
    assert_includes picker_center_rows[1].last, "Notes for this site"
    assert_includes picker_center_rows[2].last, @workspace.name
    assert_plain_center_row @mount.id.to_s, "/staff/message_center"
    assert_plain_center_row @inbox.id.to_s, "/inbox"
    assert_plain_center_row "my_messages", recording_studio_messages.my_messages_path
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=?] span.fp-type-pill", @mount.id.to_s, text: "1"
    assert_danger_unread_badge "div.grid.md\\:grid-cols-2", @mount.id.to_s
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=?] span.fp-type-pill", @inbox.id.to_s, count: 0
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=my_messages] span.fp-type-pill", count: 0
    get_picker_frame
    assert_danger_unread_badge "turbo-frame##{RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID}",
                               @mount.id.to_s
    assert_rendered_heroicon "lifebuoy"
    assert_rendered_heroicon "inbox"
    assert_rendered_heroicon "user"
  end

  test "the picker trigger names the FlatPack modal and a plain GET is the two-column page" do
    sign_in @owner
    get root_path

    assert_response :success
    assert_select "a[data-message-center-picker=true][data-modal-id=?][href=?]",
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID,
                  recording_studio_messages.message_centers_path
    assert_select "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}[data-controller*='flat-pack--modal']"
    assert_picker_loading_state
    assert_includes response.body, "preventDefault"

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_two_column_centers_grid
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=my_messages]"
    assert_select "a[data-message-center-picker=true][data-modal-id=?][href=?]",
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID,
                  recording_studio_messages.message_centers_path
    assert_select "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}[data-controller*='flat-pack--modal']"
    assert_picker_loading_state
    refute_select "div.grid.md\\:grid-cols-2 [data-message-centers-loading]"
  end

  test "the picker back control uses history back with the host root as fallback" do
    sign_in @owner

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_picker_history_back
  end

  test "a signed out visit is refused and an empty list does not error" do
    sign_in @stranger
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_equal [ "my_messages" ], picker_center_rows.map(&:first)
    refute_includes response.body, @workspace.name

    get "/dummy/empty_message_centers"

    assert_response :success
    assert_select "p", text: "Nothing here yet.", count: 2

    sign_out @stranger
    get recording_studio_messages.message_centers_path

    assert_response :redirect
  end

  test "configured copy replaces the title mine label and empty state" do
    RecordingStudioMessages.configuration.message_center_title = "Notes"
    RecordingStudioMessages.configuration.message_center_mine_label = "Just me"
    RecordingStudioMessages.configuration.message_center_empty = "All quiet."
    sign_in @owner

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_includes response.body, "Notes"
    assert_includes response.body, "Just me"
    assert_picker_history_back

    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label=?]",
                  recording_studio_messages.message_centers_path,
                  "Back"

    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label=?]",
                  recording_studio_messages.message_centers_path,
                  "Back"

    get "/dummy/empty_message_centers"

    assert_select "p", text: "All quiet.", count: 2
  end

  private

  def assert_picker_history_back
    assert_select "nav.flat-pack-page-nav[data-flat-pack--page-nav-fallback-url-value='/'] " \
                  "button[data-action='click->flat-pack--page-nav#back'][aria-label='Back']"
    assert_select "nav.flat-pack-page-nav button[data-action='click->flat-pack--page-nav#back'][href]", count: 0
    assert_select "nav.flat-pack-page-nav a[href='/'][aria-label='Back']", count: 0
    assert_select "nav.flat-pack-page-nav a[href='/'][aria-label='Home']", count: 0
    assert_select "nav.flat-pack-page-nav a[aria-label='Close']", count: 0
  end

  test "the picker close X appears only when return_to is passed" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[aria-label='Close']", count: 0

    get recording_studio_messages.message_centers_path(return_to: "/")

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href='/'][aria-label='Close']"
  end

  test "the full-page index has no turbo frame around the list" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    refute_select "turbo-frame##{RecordingStudioMessages::MessageCenterHelper::FRAME_ID}"
    refute_select "turbo-frame#messages-message-centers"
    refute_select "div.grid.md\\:grid-cols-2 turbo-frame##{RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID}"
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center][href]"
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center][data-turbo-frame]", count: 0
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center][data-turbo-action]", count: 0
    assert_plain_center_row "my_messages", recording_studio_messages.my_messages_path
    assert_plain_center_row @inbox.id.to_s, "/inbox"
    assert_plain_center_row @mount.id.to_s, "/staff/message_center"
  end

  test "desktop split shows both columns with no center selected on a plain GET" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    refute_select "turbo-frame##{RecordingStudioMessages::MessageCenterHelper::FRAME_ID}"
    assert_blank_centers_column
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=my_messages][aria-current=page]", count: 0
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center][data-turbo-frame]", count: 0
    assert_plain_center_row @inbox.id.to_s, "/inbox"
    refute_select "[data-message-centers-stack]"
    assert_two_column_centers_grid
  end

  test "the centers list is outside the chat card" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=my_messages]"
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2 .flat-pack--chat-panel"
  end

  test "the centers list is a bordered card with padding and row dividers" do
    sign_in @owner
    modal = "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}"

    get root_path

    assert_response :success
    assert_centers_list_card(modal)

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_centers_list_card("div.grid.md\\:grid-cols-2 > .fp-grid__item:first-child")
    assert_select "div.grid.md\\:grid-cols-2 > .fp-grid__item:nth-child(2) .fp-card", count: 0
    assert_centers_list_card(modal)
  end

  test "the centers page is a two-column Grid with an empty second item" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_two_column_centers_grid
    refute_includes response.body, "grid-template-columns: 340px"
    refute_select "[data-controller='flat-pack--chat-layout']"
  end

  test "selecting another center does not fill column 2" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @inbox.id)

    assert_response :success
    assert_blank_centers_column
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=?][aria-current=page]", @inbox.id.to_s, count: 0
    refute_select "div.grid.md\\:grid-cols-2", text: /Needs a reply/

    get recording_studio_messages.message_centers_path(center: @mount.id)

    assert_response :success
    assert_blank_centers_column
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=?][aria-current=page]", @mount.id.to_s, count: 0
    refute_select "div.grid.md\\:grid-cols-2", text: /Needs a reply/
  end

  test "an empty mount inbox shows empty state in the threads list and pane" do
    sign_in @owner
    get recording_studio_messages.message_groups_path(mount_id: @inbox.id)

    assert_response :success
    assert_one_empty_center("No messages")
    refute_includes response.body, "Nothing here yet."
    refute_select "textarea[name='message[body]']"
    refute_select "[data-flat-pack-chat-panel-part=header]"
  end

  test "a center with no threads stays a blank column 2 on the centers page" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @inbox.id)

    assert_response :success
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2 textarea[name='message[body]']"
    refute_select "div.grid.md\\:grid-cols-2 .fp-inline-edit"
    refute_select "div.grid.md\\:grid-cols-2 [data-flat-pack-chat-panel-part=header]"
  end

  test "a message center with no threads uses empty_thread copy and omits header and composer" do
    original = RecordingStudio.capability_options(:messages, for: Mailbox)
    RecordingStudio.set_capability_options(
      :messages,
      on: Mailbox,
      keys: [ :inbox ],
      public_contact: [ :inbox ],
      access: :inherited,
      empty_thread: {
        title: "No messages yet.",
        hint: "Journalists can reach you from the public page."
      },
      contacts: DummyCatalog::CONTACTS
    )
    RecordingStudioMessages.create_group(@inbox, title: "Your press center", actor: @owner)

    sign_in @owner
    get recording_studio_messages.message_groups_path(mount_id: @inbox.id)

    assert_response :success
    assert_one_empty_center_copy
    assert_centered_empty_pane("No messages yet.")
    refute_select "[data-flat-pack-chat-panel-part=header]"
    refute_select "textarea[name='message[body]']"
    refute_select ".fp-inline-edit"

    get recording_studio_messages.message_centers_path(center: @inbox.id)

    assert_response :success
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2 .fp-empty-state"
    refute_select "div.grid.md\\:grid-cols-2 [data-flat-pack-chat-panel-part=header]"
    refute_select "div.grid.md\\:grid-cols-2 textarea[name='message[body]']"
    refute_select "div.grid.md\\:grid-cols-2 .fp-inline-edit"

    quiet = user("Quiet")
    sign_in quiet
    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_centered_empty_pane("No messages")
    refute_select "[data-flat-pack-chat-panel-part=header]"
    refute_select "textarea[name='message[body]']"
    refute_select ".fp-inline-edit"

    get recording_studio_messages.message_centers_path(center: "my_messages")

    assert_response :success
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2 .fp-empty-state"
    refute_select "div.grid.md\\:grid-cols-2 [data-flat-pack-chat-panel-part=header]"
    refute_select "div.grid.md\\:grid-cols-2 textarea[name='message[body]']"
  ensure
    if original
      RecordingStudio.set_capability_options(:messages, on: Mailbox, **original)
    else
      RecordingStudio.set_capability_options(
        :messages,
        on: Mailbox,
        keys: [ :inbox ],
        public_contact: [ :inbox ],
        access: :inherited,
        contacts: DummyCatalog::CONTACTS
      )
    end
  end

  test "an empty center on the centers page does not fill column 2" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @inbox.id)

    assert_response :success
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2 [data-flat-pack-chat-panel-part=header]"
    refute_select "div.grid.md\\:grid-cols-2 textarea[name='message[body]']"

    quiet = user("Quiet")
    sign_in quiet
    get recording_studio_messages.my_messages_path(unread: 1)

    assert_response :success
    assert_select ".fp-empty-state", count: 1
    refute_select "[data-flat-pack--chat-layout-target=sidebar]"
    assert_select "a[aria-label=?][aria-pressed=true]", "Show all"
    refute_select "[data-flat-pack-chat-panel-part=header]"
    refute_select "textarea[name='message[body]']"
  end

  test "unread query on the centers page does not fill column 2" do
    sign_in @owner
    RecordingStudioMessages.mark_read(group_recording: @group, actor: @owner)
    get recording_studio_messages.message_centers_path(center: @mount.id, unread: 1)

    assert_response :success
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2", text: /Needs a reply/
    refute_select "div.grid.md\\:grid-cols-2 textarea[name='message[body]']"
  end

  test "unread filter on My Messages is unchanged" do
    sign_in @owner
    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select "a[aria-label=?][aria-pressed=false]", "Show unread only"

    get recording_studio_messages.my_messages_path(unread: 1)

    assert_response :success
    assert_select "a[aria-label=?][aria-pressed=true][aria-current=page]", "Show all"
    assert_includes response.body, "Needs a reply"

    get recording_studio_messages.message_groups_path(mount_id: @inbox.id, unread: 1)

    assert_response :success
    assert_select ".fp-empty-state h3", text: "No unread messages right now"
    refute_select "textarea[name='message[body]']"
  end

  test "thread query on the centers page does not fill column 2" do
    conversation("Already seen")
    RecordingStudioMessages.mark_read(group_recording: @group, actor: @owner)
    conversation("Still waiting", from: user("Later"))

    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @mount.id, thread: @group.id)

    assert_response :success
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2 .flat-pack--chat-panel"
    refute_select "div.grid.md\\:grid-cols-2 textarea[name='message[body]']"
  end

  test "a host picker page-nav item still opens the modal and is not replaced" do
    sign_in @owner
    get dummy_host_picker_nav_path

    assert_response :success
    way_in = recording_studio_messages.message_centers_path
    assert_select "a[href=?][data-message-center-picker=true][data-modal-id=?]",
                  way_in,
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID
    assert_select "a[href=?]:not([data-message-center-picker])", way_in, count: 0
    assert_select ".fp-button-group__overflow"
    assert_select ".fp-button-group-menu a[href=?]",
                  recording_studio_messages.message_centers_path(center: @mount.id),
                  text: @workspace.name
    assert_select "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}[data-controller*='flat-pack--modal']",
                  count: 1
    assert_includes response.body, "preventDefault"
    refute_includes response.body, "host-body-end-modal-slot"
  end

  test "page nav lists the other centers and omits the current one" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select ".fp-button-dropdown a[data-message-center-picker=true][href=?]",
                  recording_studio_messages.message_centers_path,
                  text: "Messages"
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @inbox.id),
                  text: "Picker mailbox"
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @mount.id),
                  text: @workspace.name
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: "my_messages"),
                  text: "My Messages"
    refute_select ".fp-button-group__overflow"

    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @mount.id),
                  text: @workspace.name
    refute_select ".fp-button-dropdown a", text: "My Messages"
    refute_select ".fp-button-group__overflow"

    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: "my_messages"),
                  text: "My Messages"
    refute_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @mount.id),
                  text: @workspace.name
    refute_select ".fp-button-group__overflow"
  end

  test "a page nav mount link stays on the centers page with a blank column 2" do
    sign_in @owner
    get recording_studio_messages.my_messages_path

    assert_response :success
    href = recording_studio_messages.message_centers_path(center: @mount.id)
    assert_select ".fp-button-dropdown a[href=?]", href, text: @workspace.name

    get href

    assert_response :success
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2", text: /Needs a reply/
  end

  test "two mounts that share a registry key stay distinct" do
    other_workspace = Workspace.create!(name: "Second press #{SecureRandom.hex(3)}")
    other_root = owned_root(other_workspace)
    other_mount = other_root.ensure_message_mount("support", actor: @owner)
    sign_in @owner

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_plain_center_row @mount.id.to_s, "/staff/message_center"
    assert_plain_center_row other_mount.id.to_s, "/staff/message_center"
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=support]", count: 0
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @mount.id),
                  text: @workspace.name
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: other_mount.id),
                  text: other_workspace.name

    get recording_studio_messages.message_centers_path(center: other_mount.id)

    assert_response :success
    assert_blank_centers_column
    assert_plain_center_row other_mount.id.to_s, "/staff/message_center"
    assert_plain_center_row @mount.id.to_s, "/staff/message_center"
  end

  test "other centers sit in one page-nav dropdown" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select ".fp-button-dropdown", count: 1
    assert_select ".fp-button-dropdown button", text: "Messages"
    assert_select ".fp-button-dropdown a[data-message-center-picker=true][data-modal-id=?][href=?]",
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID,
                  recording_studio_messages.message_centers_path
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @mount.id),
                  text: @workspace.name
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @inbox.id),
                  text: "Picker mailbox"
    refute_select ".fp-button-group-menu__row > a", text: @workspace.name
    refute_select ".fp-button-group-menu__row > a", text: "Picker mailbox"
    refute_select ".fp-button-group__overflow"
  end

  test "the page-nav centers dropdown and the picker button render at medium size" do
    sign_in @owner

    get root_path

    assert_response :success
    assert_medium_control "nav.flat-pack-page-nav a[data-message-center-picker=true]"

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_medium_control ".fp-top-nav .fp-button-dropdown button.fp-button-dropdown__trigger"
  end

  test "a thread show also has the centers dropdown" do
    sign_in @owner
    get recording_studio_messages.message_group_path(@group)

    assert_response :success
    assert_select ".fp-button-dropdown button", text: @workspace.name
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: "my_messages"),
                  text: "My Messages"
    refute_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @mount.id),
                  text: @workspace.name
  end

  test "a plain GET of message centers has a blank column 2 and a picker modal" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_two_column_centers_grid
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center]"
    assert_blank_centers_column
    refute_select "div.grid.md\\:grid-cols-2 .flat-pack--chat-panel"
    refute_select "div.grid.md\\:grid-cols-2", text: /Needs a reply/
    assert_select "a[data-message-center-picker=true][data-modal-id=?]",
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID
    assert_select "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}[data-controller*='flat-pack--modal']"
  end

  test "a forged center param does not fill column 2" do
    sign_in @owner

    get recording_studio_messages.message_centers_path(center: "messages")

    assert_response :success
    assert_blank_centers_column
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=my_messages][aria-current=page]", count: 0
    refute_select "div.grid.md\\:grid-cols-2", text: /Needs a reply/

    get recording_studio_messages.message_centers_path(center: "support")

    assert_response :success
    assert_blank_centers_column
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=my_messages][aria-current=page]", count: 0
  end

  test "the centers page does not run host panel header hooks" do
    sign_in @owner

    get recording_studio_messages.message_centers_path(center: @mount.id)

    assert_response :success
    assert_blank_centers_column
    assert_select "#dummy-thread-status", count: 0

    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_select "#dummy-thread-status"
  end

  def assert_medium_control(selector)
    nodes = css_select(selector)
    assert_equal 1, nodes.size, selector
    classes = nodes.first["class"].to_s.split
    medium = FlatPack::Button::Component::SIZES.fetch(:md).split
    small = FlatPack::Button::Component::SIZES.fetch(:sm).split - medium

    medium.each { |token| assert_includes classes, token }
    small.each { |token| refute_includes classes, token }
  end

  def assert_danger_unread_badge(scope, key)
    badges = css_select("#{scope} a[data-message-center='#{key}'] span.fp-type-pill")
    assert_equal 1, badges.size
    classes = badges.first["class"].to_s
    assert_includes classes, "bg-[var(--badge-danger-background-color)]"
    assert_includes classes, "text-[var(--badge-danger-text-color)]"
    refute_includes classes, "bg-[var(--badge-primary-background-color)]"
  end

  test "the picker modal loads two shimmer rows, then the same list" do
    sign_in @owner
    get root_path

    assert_response :success
    assert_picker_loading_state
    modal = "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}"
    assert_select "#{modal} h2", text: "Messages"
    assert_select "#{modal} [aria-label=Close], #{modal} button[aria-label='Close']"
    assert_select "#{modal} [data-message-centers-loading][role=status][aria-label=?]",
                  "Loading messages",
                  count: 1
    assert_select "#{modal} [data-message-centers-loading] [aria-hidden=true]"
    assert_select "#{modal} [data-message-centers-loading] [class*='--skeleton-background-color']",
                  count: 6
    refute_select "#{modal} span.fp-type-pill"
    refute_select "#{modal} a[data-message-center]"

    get_picker_frame

    assert_response :success
    assert_select "turbo-frame##{RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID}[target=_top]"
    assert_select "turbo-frame##{RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID} a[data-message-center=my_messages]"
    assert_select "a[data-message-center=?]", @mount.id.to_s
    refute_select "[data-message-centers-loading]"
    refute_select "div.grid.md\\:grid-cols-2"
  end

  test "a picker frame request with root_id lists that root" do
    sign_in @owner
    other = Workspace.create!(name: "Other #{SecureRandom.hex(3)}")
    other_root = owned_root(other)
    other_root.ensure_message_mount("support", actor: @owner)

    get_picker_frame(root_id: @root.id)

    assert_response :success
    assert_select "a[data-message-center=?]", @mount.id.to_s
    refute_includes response.body, other.name
  end

  def get_picker_frame(root_id: nil)
    path = recording_studio_messages.message_centers_path
    path = recording_studio_messages.message_centers_path(root_id: root_id) if root_id.present?
    get path, headers: { "Turbo-Frame" => RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID }
  end

  def assert_picker_loading_state
    modal = "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}"
    frame = "#{modal} turbo-frame##{RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID}"
    assert_select "#{modal} h2", text: "Messages"
    assert_select frame
    assert_select "#{frame}[src=?]", recording_studio_messages.message_centers_path
    assert_select "#{frame}[loading=lazy]"
    assert_select "#{frame}[target=_top]"
    assert_centers_list_card("#{modal} [data-message-centers-loading]")
    assert_select "#{modal} [data-message-centers-loading] ul.flat-pack-list.flat-pack-list-divided > li",
                  count: RecordingStudioMessages::MessageCenterHelper::PICKER_LOADING_ROWS
    assert_select "#{modal} [data-message-centers-loading][role=status][aria-label=?]",
                  "Loading messages",
                  count: 1
    assert_loading_skeleton_bars_are_separated(modal)
    refute_select "#{modal} [data-flat-pack-spinner], #{modal} svg[role=status]"
  end

  def assert_loading_skeleton_bars_are_separated(modal)
    scope = "#{modal} [data-message-centers-loading]"
    stack = "#{scope} li > .min-w-0.flex-1 > .flex.flex-col.gap-\\[var\\(--stack-gap-sm\\)\\].items-start"
    assert_select stack, count: RecordingStudioMessages::MessageCenterHelper::PICKER_LOADING_ROWS
    assert_select "#{stack} > [role=status].h-4", count: 2
    assert_select "#{stack} > [role=status].h-3", count: 2
    assert_select "#{stack} > [role=status][style*='width: 46%']", count: 1
    assert_select "#{stack} > [role=status][style*='width: 38%']", count: 1
    assert_select "#{stack} > [role=status][style*='width: 62%']", count: 1
    assert_select "#{stack} > [role=status][style*='width: 54%']", count: 1
    assert_select "#{scope} li > .min-w-0.flex-1 > [role=status]", count: 0
    assert_select "#{scope} li > span.mr-2 > [role=status][style*='width: 24px'][style*='height: 24px']",
                  count: RecordingStudioMessages::MessageCenterHelper::PICKER_LOADING_ROWS
  end

  def assert_centers_list_card(scope)
    cards = css_select("#{scope} .fp-card[data-fp-card-padding=md]")
    assert_equal 1, cards.size
    classes = cards.first["class"].to_s.split
    assert_includes classes, "border"
    assert_includes classes, "border-[var(--card-border-color)]"
    assert_includes classes, "p-[var(--card-padding-md)]"
    refute_includes classes, "p-[var(--card-padding-lg)]"
    refute_includes classes, "border-0"
    assert_equal 1, css_select("#{scope} ul.flat-pack-list.flat-pack-list-divided").size
    assert_operator css_select("#{scope} ul.flat-pack-list.flat-pack-list-divided > li").size, :>=, 2
  end

  def assert_two_column_centers_grid
    assert_select "div.grid.md\\:grid-cols-2"
    assert_select "div.grid.md\\:grid-cols-2 > .fp-grid__item", count: 2
    assert_select "div.grid.md\\:grid-cols-2 > .fp-grid__item:first-child a[data-message-center]"
    assert_select "div.grid.md\\:grid-cols-2 > .fp-grid__item:nth-child(2) a", count: 0
    assert_select "div.grid.md\\:grid-cols-2 > .fp-grid__item:nth-child(2) .fp-empty-state",
                  count: 0
    refute_select "div.grid.md\\:grid-cols-2 [data-controller='flat-pack--chat-layout']"
    refute_includes response.body, 'sidebar_width: "340px"'
  end

  def assert_blank_centers_column
    refute_select "[data-message-centers-pane]"
    refute_select "div.grid.md\\:grid-cols-2 .fp-empty-state"
    refute_select "div.grid.md\\:grid-cols-2 .flat-pack--chat-panel"
    refute_select "div.grid.md\\:grid-cols-2 textarea[name='message[body]']"
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center][data-turbo-frame]", count: 0
  end

  def assert_plain_center_row(key, href)
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=?][href=?]", key, href
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=?][data-turbo-frame]", key, count: 0
    assert_select "div.grid.md\\:grid-cols-2 a[data-message-center=?][data-turbo-action]", key, count: 0
  end

  def assert_one_empty_center(title)
    hint = "They show up when you contact a site, when someone contacts you, " \
           "or when someone starts a conversation with you."
    assert_no_thread_list_sidebar
    assert_select ".fp-empty-state", count: 1
    assert_select ".fp-empty-state h3", text: title
    assert_select ".fp-empty-state p", text: hint
  end

  def assert_one_empty_center_copy
    assert_no_thread_list_sidebar
    assert_select ".fp-empty-state", count: 1
    assert_select ".fp-empty-state h3", text: "No messages yet."
    assert_select ".fp-empty-state p",
                  text: "Journalists can reach you from the public page."
  end

  def assert_no_thread_list_sidebar
    if css_select("div.grid.md\\:grid-cols-2").any?
      refute_select "[data-message-centers-pane] [data-flat-pack--chat-layout-target=sidebar]"
    else
      refute_select "[data-flat-pack--chat-layout-target=sidebar]"
    end
  end

  def assert_centered_empty_pane(title)
    assert_select ".flex.min-h-full.items-center.justify-center .fp-empty-state h3", text: title
  end

  def assert_centered_pane_in(scope, title)
    assert_select "#{scope} .flex.min-h-full.items-center.justify-center .fp-empty-state h3", text: title
  end

  def center_rows
    css_select("a[data-message-center]").map { |node| [ node["data-message-center"], node.text.squish ] }
  end

  def picker_center_rows
    css_select("div.grid.md\\:grid-cols-2 a[data-message-center]").map { |node|
      [ node["data-message-center"], node.text.squish ]
    }
  end

  def copy_settings
    configuration = RecordingStudioMessages.configuration
    {
      title: configuration.message_center_title,
      mine: configuration.message_center_mine_label,
      empty: configuration.message_center_empty
    }
  end

  def restore_copy(settings)
    configuration = RecordingStudioMessages.configuration
    configuration.message_center_title = settings[:title]
    configuration.message_center_mine_label = settings[:mine]
    configuration.message_center_empty = settings[:empty]
  end

  def user(name)
    User.create!(
      email: "#{name.parameterize}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      confirmed_at: Time.current,
      name: name
    )
  end

  def conversation(title, from: @owner)
    group = RecordingStudioMessages.create_group(@mount, title: title, actor: @owner)
    grant!(group, from, :edit) if from != @owner
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "#{title} body",
      actor: from,
      notify: false
    )
    group
  end

  def grant!(recording, actor, role)
    result = RecordingStudioAccessible.grant_access(
      recording: recording,
      actor: actor,
      role: role,
      manager_actor: @owner
    )
    raise result.error if result.failure?
  end

  def owned_root(recordable)
    root = RecordingStudio.create_root_recording!(recordable, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    root
  end
end
