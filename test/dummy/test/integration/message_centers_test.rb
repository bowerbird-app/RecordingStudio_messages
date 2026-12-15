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
    workspace = Workspace.create!(name: "Picker #{SecureRandom.hex(3)}")
    @root = owned_root(workspace)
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
    group = RecordingStudioMessages.create_group(@mount, title: "Needs a reply", actor: @owner)
    writer = user("Writer")
    grant!(group, writer, :edit)
    RecordingStudioMessages.send_message(
      group_recording: group,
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
    assert_equal modal, center_rows
    assert_equal [ "my_messages", "inbox", "support" ], center_rows.map(&:first)
    assert_includes center_rows[0].last, "My Messages"
    assert_includes center_rows[0].last, "Personal messages"
    assert_includes center_rows[1].last, "Site mailbox"
    assert_includes center_rows[1].last, "Notes for this site"
    assert_includes center_rows[2].last, "Studio help"
    assert_select "a[data-message-center=support][href=?]", "/staff/message_center"
    assert_select "a[data-message-center=inbox][href=?]", "/inbox"
    assert_select "a[data-message-center=my_messages][href=?]", "/recording_studio_messages/my_messages"
    assert_select "a[data-message-center=support] span.fp-type-pill", text: "1"
    assert_select "a[data-message-center=inbox] span.fp-type-pill", count: 0
    assert_select "a[data-message-center=my_messages] span.fp-type-pill", count: 0
    assert_rendered_heroicon "lifebuoy"
    assert_rendered_heroicon "inbox"
    assert_rendered_heroicon "user"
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
    assert_equal [ "my_messages" ], center_rows.map(&:first)
    refute_includes response.body, "Studio help"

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
                  "Notes"

    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label=?]",
                  recording_studio_messages.message_centers_path,
                  "Notes"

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

  def center_rows
    css_select("a[data-message-center]").map { |node| [ node["data-message-center"], node.text.squish ] }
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
