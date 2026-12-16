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
    modal = center_rows
    assert_select "a[href=?][data-modal-id=?][data-message-center-picker=true]",
                  recording_studio_messages.message_centers_path,
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID
    assert_includes response.body, "preventDefault"
    assert_rendered_heroicon "chat-bubble-left-right", selector: "a[data-message-center-picker]"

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
    assert_select "[data-message-centers-split] a[data-message-center=?][href=?]",
                  @mount.id.to_s,
                  recording_studio_messages.message_centers_path(center: @mount.id)
    assert_select "[data-message-centers-split] a[data-message-center=?][href=?]",
                  @inbox.id.to_s,
                  recording_studio_messages.message_centers_path(center: @inbox.id)
    assert_select "[data-message-centers-split] a[data-message-center=my_messages][href=?]",
                  recording_studio_messages.message_centers_path(center: "my_messages")
    assert_select "[data-message-centers-split] a[data-message-center=?] span.fp-type-pill", @mount.id.to_s, text: "1"
    assert_select "[data-message-centers-split] a[data-message-center=?] span.fp-type-pill", @inbox.id.to_s, count: 0
    assert_select "[data-message-centers-split] a[data-message-center=my_messages] span.fp-type-pill", count: 0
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
    assert_includes response.body, "preventDefault"

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select "[data-message-centers-split][data-controller='flat-pack--chat-layout']"
    assert_select "[data-message-centers-list] a[data-message-center=my_messages]"
    assert_select "a[data-message-center-picker=true][data-modal-id=?][href=?]",
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID,
                  recording_studio_messages.message_centers_path
    assert_select "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}[data-controller*='flat-pack--modal']"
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

  test "desktop split shows both columns with no center selected on a plain GET" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select "turbo-frame##{RecordingStudioMessages::MessageCenterHelper::FRAME_ID}"
    assert_select "[data-message-centers-split] a[data-message-center=my_messages][aria-current=page]", count: 0
    assert_select "[data-message-centers-split] a[data-message-center=inbox][aria-current=page]", count: 0
    assert_select "[data-message-centers-split] a[data-message-center=my_messages][data-turbo-frame=?][data-turbo-action=advance]",
                  RecordingStudioMessages::MessageCenterHelper::FRAME_ID
    assert_select "[data-message-centers-split] a[data-message-center=?][href=?]",
                  @inbox.id.to_s,
                  recording_studio_messages.message_centers_path(center: @inbox.id)
    refute_select "[data-message-centers-pane]", text: /Needs a reply/
    assert_select "[data-message-centers-pane] .fp-empty-state h3", text: "Pick a message center"
    refute_select "[data-message-centers-stack]"
    assert_select "[data-message-centers-list] a[data-message-center=my_messages]"
    assert_select "[data-message-centers-split][data-controller='flat-pack--chat-layout']"
    assert_select "[data-message-centers-pane] [data-controller='flat-pack--chat-layout']", count: 0
    assert_includes response.body, "grid-template-columns: 340px"
  end

  test "the centers list is outside the chat card" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select "[data-message-centers-split] [data-message-centers-list] a[data-message-center=my_messages]"
    assert_select "[data-message-centers-list] [data-controller='flat-pack--chat-layout']", count: 0
    assert_select "[data-message-centers-pane] [data-controller='flat-pack--chat-layout']", count: 0
    assert_select "[data-message-centers-pane] .fp-empty-state", count: 1
    refute_select "[data-message-centers-pane] .flat-pack--chat-panel"
  end

  test "centers list, thread list, and pane do not wrap in Card padding lg" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    refute_select "[data-message-centers-list] [data-fp-card-padding]"
    refute_select "[data-message-centers-pane] [data-fp-card-padding]"
  end

  test "the centers column uses Chat::Layout sidebar width 340px" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select "[data-message-centers-split][data-controller='flat-pack--chat-layout']"
    assert_includes response.body, "grid-template-columns: 340px minmax(0, 1fr)"
    refute_select "[data-fp-grid-cols]"
  end

  test "selecting another center swaps the pane and the selected row" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @inbox.id)

    assert_response :success
    assert_select "[data-message-centers-split] a[data-message-center=?][aria-current=page]", @inbox.id.to_s
    assert_select "[data-message-centers-split] a[data-message-center=my_messages][aria-current=page]", count: 0
    assert_select "turbo-frame##{RecordingStudioMessages::MessageCenterHelper::FRAME_ID} [data-message-centers-pane]"
    refute_select "[data-message-centers-pane]", text: /Needs a reply/
    assert_select "[data-message-centers-pane] .fp-empty-state"
    refute_select "[data-message-centers-pane] textarea[name='message[body]']"
    refute_select "[data-message-centers-pane] .fp-inline-edit"

    get recording_studio_messages.message_centers_path(center: @mount.id)

    assert_response :success
    assert_select "[data-message-centers-split] a[data-message-center=?][aria-current=page]", @mount.id.to_s
    assert_select "[data-message-centers-pane]", text: /Needs a reply/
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

  test "a center with no threads shows empty state in the threads list and pane" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @inbox.id)

    assert_response :success
    assert_one_empty_center("No messages")
    refute_includes response.body, "Nothing here yet."
    refute_select "[data-message-centers-pane] textarea[name='message[body]']"
    refute_select "[data-message-centers-pane] .fp-inline-edit"
    refute_select "[data-message-centers-pane] [data-flat-pack-chat-panel-part=header]"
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
    assert_select "[data-message-centers-pane] .fp-empty-state h3", text: "No messages yet."
    assert_select "[data-message-centers-pane] .fp-empty-state p",
                  text: "Journalists can reach you from the public page."
    assert_centered_pane_in("[data-message-centers-pane]", "No messages yet.")
    refute_select "[data-message-centers-pane] [data-flat-pack-chat-panel-part=header]"
    refute_select "[data-message-centers-pane] textarea[name='message[body]']"
    refute_select "[data-message-centers-pane] .fp-inline-edit"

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
    assert_select "[data-message-centers-pane] .fp-empty-state h3", text: "No messages"
    assert_centered_pane_in("[data-message-centers-pane]", "No messages")
    refute_select "[data-message-centers-pane] [data-flat-pack-chat-panel-part=header]"
    refute_select "[data-message-centers-pane] textarea[name='message[body]']"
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

  test "an empty center and unread My Messages render one EmptyState and no thread list" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @inbox.id)

    assert_response :success
    assert_select "[data-message-centers-pane] .fp-empty-state", count: 1
    refute_select "[data-message-centers-pane] [data-flat-pack--chat-layout-target=sidebar]"
    refute_select "[data-message-centers-pane] [data-flat-pack-chat-panel-part=header]"
    refute_select "[data-message-centers-pane] textarea[name='message[body]']"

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

  test "unread filter with no unread threads shows empty state in the threads list and pane" do
    sign_in @owner
    RecordingStudioMessages.mark_read(group_recording: @group, actor: @owner)
    get recording_studio_messages.message_centers_path(center: @mount.id, unread: 1)

    assert_response :success
    assert_one_empty_center("No unread messages right now")
    refute_includes response.body, "Nothing here yet."
    refute_select "[data-message-centers-pane] textarea[name='message[body]']"
    refute_select "[data-message-centers-pane]", text: /Needs a reply/
  end

  test "unread filter on the split pane stays on message centers" do
    sign_in @owner
    get recording_studio_messages.message_centers_path(center: "my_messages")

    assert_response :success
    assert_select "[data-message-centers-pane] a[aria-label=?][aria-pressed=false][data-turbo-frame=?][data-turbo-action=advance]",
                  "Show unread only",
                  RecordingStudioMessages::MessageCenterHelper::FRAME_ID
    assert_select "[data-message-centers-pane] a[aria-label=?][href=?]",
                  "Show unread only",
                  recording_studio_messages.message_centers_path(
                    center: "my_messages",
                    unread: 1,
                    thread: @group.id
                  )

    get recording_studio_messages.message_centers_path(center: "my_messages", unread: 1)

    assert_response :success
    assert_select "[data-message-centers-pane] a[aria-label=?][aria-pressed=true][aria-current=page]", "Show all"
    assert_select "[data-message-centers-pane]", text: /Needs a reply/

    get recording_studio_messages.message_centers_path(center: @inbox.id, unread: 1)

    assert_response :success
    assert_select "[data-message-centers-pane] .fp-empty-state h3", text: "No unread messages right now"
    refute_select "[data-message-centers-pane] textarea[name='message[body]']"
  end

  test "unread filter on the centers page keeps the selected thread" do
    read = conversation("Already seen")
    RecordingStudioMessages.mark_read(group_recording: read, actor: @owner)
    still_unread = conversation("Still waiting", from: user("Later"))

    sign_in @owner
    get recording_studio_messages.message_centers_path(center: @mount.id, thread: @group.id)

    assert_response :success
    href = recording_studio_messages.message_centers_path(
      center: @mount.id,
      unread: 1,
      thread: @group.id
    )
    assert_select "[data-message-centers-pane] a[aria-label=?][href=?][data-turbo-frame=?]",
                  "Show unread only",
                  href,
                  RecordingStudioMessages::MessageCenterHelper::FRAME_ID

    get href

    assert_response :success
    assert_select "[data-message-centers-pane] .flat-pack--chat-panel", text: /Needs a reply/
    assert_select "[data-message-centers-pane] textarea[name='message[body]']"
    assert_select "[data-flat-pack--chat-layout-target=sidebar]", text: /Needs a reply/
    assert_select "[data-flat-pack--chat-layout-target=sidebar]", text: /Still waiting/
    refute_select "[data-flat-pack--chat-layout-target=sidebar]", text: /Already seen/
    assert_select "[data-message-centers-pane] a[aria-label=?][href*='thread=#{@group.id}']", "Show all"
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

  test "a page nav mount link opens the picker pane" do
    sign_in @owner
    get recording_studio_messages.my_messages_path

    assert_response :success
    href = recording_studio_messages.message_centers_path(center: @mount.id)
    assert_select ".fp-button-dropdown a[href=?]", href, text: @workspace.name

    get href

    assert_response :success
    assert_select "[data-message-centers-split] a[data-message-center=?][aria-current=page]", @mount.id.to_s
    assert_select "[data-message-centers-pane]", text: /Needs a reply/
  end

  test "two mounts that share a registry key stay distinct" do
    other_workspace = Workspace.create!(name: "Second press #{SecureRandom.hex(3)}")
    other_root = owned_root(other_workspace)
    other_mount = other_root.ensure_message_mount("support", actor: @owner)
    sign_in @owner

    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select "[data-message-centers-split] a[data-message-center=?][href=?]",
                  @mount.id.to_s,
                  recording_studio_messages.message_centers_path(center: @mount.id)
    assert_select "[data-message-centers-split] a[data-message-center=?][href=?]",
                  other_mount.id.to_s,
                  recording_studio_messages.message_centers_path(center: other_mount.id)
    assert_select "[data-message-centers-split] a[data-message-center=support]", count: 0
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: @mount.id),
                  text: @workspace.name
    assert_select ".fp-button-dropdown a[href=?]",
                  recording_studio_messages.message_centers_path(center: other_mount.id),
                  text: other_workspace.name

    get recording_studio_messages.message_centers_path(center: other_mount.id)

    assert_response :success
    assert_select "[data-message-centers-split] a[data-message-center=?][aria-current=page]", other_mount.id.to_s
    assert_select "[data-message-centers-split] a[data-message-center=?][aria-current=page]", @mount.id.to_s, count: 0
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

  test "a plain GET of message centers has no thread list and one pick empty state" do
    sign_in @owner
    get recording_studio_messages.message_centers_path

    assert_response :success
    assert_select "[data-message-centers-split][data-controller='flat-pack--chat-layout']"
    assert_includes response.body, "grid-template-columns: 340px"
    assert_select "[data-message-centers-list] a[data-message-center]"
    assert_select "[data-message-centers-pane] .fp-empty-state", count: 1
    assert_select "[data-message-centers-pane] .fp-empty-state h3", text: "Pick a message center"
    assert_select "[data-message-centers-pane] .flex.min-h-full.items-center.justify-center .fp-empty-state"
    refute_select "[data-message-centers-pane] [data-flat-pack--chat-layout-target=sidebar]"
    refute_select "[data-message-centers-pane] .flat-pack--chat-panel"
    refute_select "[data-message-centers-pane]", text: /Needs a reply/
    assert_select "a[data-message-center-picker=true][data-modal-id=?]",
                  RecordingStudioMessages::MessageCenterHelper::MODAL_ID
  end

  test "a forged center param falls back to My Messages" do
    sign_in @owner

    get recording_studio_messages.message_centers_path(center: "messages")

    assert_response :success
    assert_select "[data-message-centers-split] a[data-message-center=my_messages][aria-current=page]"
    assert_select "[data-message-centers-pane]", text: /Needs a reply/

    get recording_studio_messages.message_centers_path(center: "support")

    assert_response :success
    assert_select "[data-message-centers-split] a[data-message-center=my_messages][aria-current=page]"
  end

  test "the picker pane does not run host panel header hooks" do
    sign_in @owner

    get recording_studio_messages.message_centers_path(center: @mount.id)

    assert_response :success
    assert_select "#dummy-thread-status", count: 0

    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_select "#dummy-thread-status"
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
    if css_select("[data-message-centers-split]").any?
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
    css_select("[data-message-centers-split] a[data-message-center]").map { |node|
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
