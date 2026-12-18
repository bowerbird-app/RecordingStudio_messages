# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class MyMessagesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @customer = User.find_by!(email: "casey@example.com")
  end

  test "my messages lists direct grants across mounts with the message center name on each row" do
    sign_in @customer
    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select "[data-controller='flat-pack--chat-layout']"
    assert_includes response.body, "My messages"
    assert_select "h1", count: 0
    assert_select "[data-flat-pack--chat-layout-target='sidebar'] h2 span.truncate[title=?]",
                  "My messages", text: "My messages"
    assert_includes response.body, "Studio help"
    assert_includes response.body, "Launch notes"
    assert_includes response.body, "Site inbox"
    assert_includes response.body, DummyCatalog.studio_workspace.name
    assert_includes response.body, DummyCatalog.mailbox.name
    assert_select "a[href=?][data-turbo-stream]",
                  recording_studio_messages.my_message_path(DummyCatalog.support_group_recording)
    assert_select "a[href=?][data-turbo-stream]",
                  recording_studio_messages.my_message_path(DummyCatalog.inbox_group_recording)
    refute_select "a[href=?][data-turbo-frame=?]",
                  recording_studio_messages.my_message_path(DummyCatalog.support_group_recording),
                  "messages-message-center-panel"
    refute_includes response.body, recording_studio_messages.message_group_path(DummyCatalog.empty_group_recording)
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label=?]",
                  recording_studio_messages.message_centers_path,
                  "Back"
  end

  test "opening a conversation from my messages keeps the sidebar and names the mount parent" do
    sign_in @customer
    group = DummyCatalog.inbox_group_recording
    get recording_studio_messages.my_message_path(group)

    assert_response :success
    assert_includes response.body, "My messages"
    assert_includes response.body, "Studio help"
    assert_includes response.body, "Site inbox"
    assert_includes response.body, DummyCatalog.studio_workspace.name
    assert_includes response.body, "Did the press stills land?"
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label=?]",
                  recording_studio_messages.my_messages_path,
                  "My messages"
    refute_includes response.body, recording_studio_messages.message_groups_path(
      mount_id: DummyCatalog.inbox_mount_recording.id
    )
  end

  test "a member who can view the workspace keeps the my messages back link and host chrome" do
    sign_in @staff
    get recording_studio_messages.my_message_path(DummyCatalog.support_group_recording)

    assert_response :success
    assert_select ".flat-pack-page-nav"
    assert_select "a[href=?]", recording_studio_messages.my_messages_path
    assert_includes response.body, DummyCatalog.studio_workspace.name
    assert_includes response.body, "dummy-thread-status"
    assert_includes response.body, "Attach a page"
    assert_includes response.body, "Manage access"
  end

  test "a turbo frame open from my messages still authorizes the conversation" do
    sign_in @customer
    group = DummyCatalog.support_group_recording

    get recording_studio_messages.my_message_path(group),
        headers: { "Turbo-Frame" => "messages-message-center-panel" }

    assert_response :success
    assert_select "turbo-frame#messages-message-center-panel"
    assert_includes response.body, "The homepage hero feels a bit loud"
    refute_includes response.body, "flat-pack--chat-layout"
  end

  test "staff sees the inherited inbox on the mount message center and not in my messages" do
    sign_in @staff
    get inbox_path

    assert_response :success
    assert_includes response.body, "Site inbox"
    assert_includes response.body, "Did the press stills land?"

    get recording_studio_messages.my_messages_path

    assert_response :success
    refute_includes response.body, "Site inbox"
    assert_includes response.body, "Studio help"
  end

  test "staff message center list is unchanged and still uses mount routes" do
    sign_in @staff
    get staff_message_center_path

    assert_response :success
    assert_includes response.body, "Studio help"
    assert_includes response.body, "Launch notes"
    refute_includes response.body, "Site inbox"
    assert_select "a[href=?][data-turbo-frame=?]",
                  recording_studio_messages.message_group_path(DummyCatalog.support_group_recording),
                  "messages-message-center-panel"
  end

  test "unranked grants stay off my messages and the index still renders" do
    Current.actor = @staff
    group = RecordingStudioMessages.create_group(
      DummyCatalog.support_mount_recording,
      title: "Download leak",
      actor: @staff
    )
    grant_view!(group, @customer)
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Secret preview",
      actor: @staff,
      notify: false
    )
    stamp_role!(group, @customer, "download")
    stamp_last_message_at!(group, 1.day.from_now)

    sign_in @customer
    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_includes response.body, "My messages"
    assert_includes response.body, "Studio help"
    refute_includes response.body, "Download leak"
    refute_includes response.body, "Secret preview"
  end

  test "a foreign after_id is ignored and the first page still renders" do
    Current.actor = @staff
    foreign = RecordingStudioMessages.create_group(
      DummyCatalog.support_mount_recording,
      title: "Staff only cursor",
      actor: @staff
    )
    RecordingStudioMessages.send_message(
      group_recording: foreign,
      body: "Not in Casey inbox",
      actor: @staff,
      notify: false
    )
    root = RecordingStudio.root_recording_for(DummyCatalog.studio_workspace)

    sign_in @customer
    get recording_studio_messages.my_messages_path(after_id: foreign.id)
    assert_response :success
    assert_includes response.body, "Studio help"

    get recording_studio_messages.my_messages_path(after_id: root.id)
    assert_response :success
    assert_includes response.body, "Studio help"
  end

  test "index auto-select does not mark the first conversation read" do
    Current.actor = @staff
    first = seeded_unread_conversation("First unread")
    stamp_last_message_at!(first, 2.minutes.from_now)
    second = seeded_unread_conversation("Second unread")
    stamp_last_message_at!(second, 3.minutes.from_now)

    sign_in @customer
    get recording_studio_messages.my_messages_path

    assert_response :success
    refute_includes response.body, ">All<"
    refute_includes response.body, ">Unread<"
    refute_select ".fp-tabular-nums", text: "1"
    assert RecordingStudioMessages.unread?(group_recording: first, actor: @customer)
    assert RecordingStudioMessages.unread?(group_recording: second, actor: @customer)
    assert_select "a[href=?][aria-label=?][title=?]",
                  recording_studio_messages.my_messages_path(unread: 1),
                  "Show unread only",
                  "Show unread only"
    assert_rendered_heroicon "bell-alert", variant: "outline"
    assert_select "[data-unread=true]", minimum: 2
    refute_select "a[aria-current=page][aria-label=?]", "Show unread only"
    assert_select "turbo-frame#messages-unread-badge"
    assert_select "turbo-frame#messages-unread-dot-#{first.id}"
    assert_select "turbo-frame#messages-unread-dot-#{first.id} [class*='avatar-status-busy']"
  end

  test "explicit show marks read and clears that conversation's notices" do
    Current.actor = @staff
    kept = seeded_unread_conversation("Keep notice", notify: true)
    opened = seeded_unread_conversation("Open notice", notify: true)

    sign_in @customer
    get recording_studio_messages.my_message_path(opened)

    assert_response :success
    refute RecordingStudioMessages.unread?(group_recording: opened, actor: @customer)
    assert RecordingStudioMessages.unread?(group_recording: kept, actor: @customer)
    assert_not_nil notice_for(opened).read_at
    assert_nil notice_for(kept).read_at
  end

  test "explicit turbo show updates that row's unread dot and the badge without remounting the unread list" do
    Current.actor = @staff
    kept = seeded_unread_conversation("Keep unread")
    opened = seeded_unread_conversation("Open from unread")
    before = RecordingStudioMessages.unread_count(actor: @customer)

    sign_in @customer
    get recording_studio_messages.my_messages_path(unread: 1)

    assert_response :success
    assert_includes response.body, "Open from unread"
    assert_includes response.body, "Keep unread"
    assert_select "turbo-frame#messages-unread-badge", text: before.to_s
    assert_select "a[href=?][data-turbo-stream]", recording_studio_messages.my_message_path(opened)

    get recording_studio_messages.my_message_path(opened), as: :turbo_stream

    assert_response :success
    assert_equal Mime[:turbo_stream], response.media_type
    refute RecordingStudioMessages.unread?(group_recording: opened, actor: @customer)
    assert RecordingStudioMessages.unread?(group_recording: kept, actor: @customer)
    assert_equal before - 1, RecordingStudioMessages.unread_count(actor: @customer)
    targets = css_select("turbo-stream").map { |node| node["target"] }
    assert_equal(
      [
        "messages-message-center-panel",
        "messages-unread-dot-#{opened.id}",
        "messages-unread-badge"
      ].sort,
      targets.sort
    )
    assert_includes stream_html("messages-message-center-panel"), "Open from unread"
    refute_includes stream_html("messages-unread-dot-#{opened.id}"), "avatar-status-busy-color"
    assert_match(/>#{Regexp.escape((before - 1).to_s)}</, stream_html("messages-unread-badge"))
    refute_includes response.body, "flat-pack--chat-layout"
    refute_includes response.body, "Keep unread"
  end

  test "unread filter lists only unread conversations" do
    Current.actor = @staff
    unread = seeded_unread_conversation("Still unread")
    read = seeded_unread_conversation("Already opened")
    RecordingStudioMessages.mark_read(group_recording: read, actor: @customer)

    sign_in @customer
    get recording_studio_messages.my_messages_path(unread: 1)

    assert_response :success
    assert_includes response.body, "Still unread"
    refute_includes response.body, "Already opened"
    assert_select "a[href=?]", recording_studio_messages.my_message_path(unread)
    assert_select "a[href=?][aria-label=?][title=?][aria-current=page]",
                  recording_studio_messages.my_messages_path,
                  "Show all",
                  "Show all"
    assert_rendered_heroicon "bell-alert", variant: "solid"
    assert_select "[data-unread=true]", minimum: 1
    refute_select ".fp-tabular-nums", text: "1"
  end

  test "unread filter toggle drops after_id and keeps other query params" do
    sign_in @customer
    get recording_studio_messages.my_messages_path(
      after_id: DummyCatalog.support_group_recording.id,
      foo: "1"
    )

    assert_response :success
    assert_select "a[aria-label=?][href*='unread=1']", "Show unread only"
    assert_select "a[aria-label=?][href*='foo=1']", "Show unread only"
    refute_select "a[aria-label=?][href*='after_id']", "Show unread only"
  end

  test "opening a conversation older than the first page pins it at the top of the sidebar" do
    Current.actor = @staff
    older = seeded_unread_conversation("Buried thread")
    stamp_last_message_at!(older, Time.zone.parse("2020-01-01 00:00:00"))
    page_size = RecordingStudioMessages::MyMessagesController::PAGE_SIZE
    page_size.times do |index|
      newer = seeded_unread_conversation("Newer page #{index}")
      stamp_last_message_at!(newer, Time.zone.parse("2027-01-01 00:00:00") + index.minutes)
    end

    sign_in @customer
    get recording_studio_messages.my_messages_path

    assert_response :success
    refute_select "[data-flat-pack--chat-layout-target='sidebar'] a[href=?]",
                  recording_studio_messages.my_message_path(older)

    get recording_studio_messages.my_message_path(older)

    assert_response :success
    sidebar = css_select("[data-flat-pack--chat-layout-target='sidebar'] a[data-turbo-stream]")
    assert_equal recording_studio_messages.my_message_path(older), sidebar.first["href"]
    assert_equal "page", sidebar.first["aria-current"]
    assert_includes sidebar.first.text, "Buried thread"
    assert_includes css_select("[data-flat-pack--chat-layout-target='sidebar']").text, "Newer page 0"
  end

  test "page nav omits the close X unless return_to is passed" do
    sign_in @customer
    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[aria-label='Close']", count: 0

    get recording_studio_messages.my_messages_path(return_to: "/")

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href='/'][aria-label='Close']"

    get recording_studio_messages.my_message_path(DummyCatalog.support_group_recording)

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[aria-label='Close']", count: 0

    get recording_studio_messages.my_message_path(DummyCatalog.support_group_recording, return_to: "/")

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href='/'][aria-label='Close']"
  end

  test "an empty list with no filter shows the no messages empty state" do
    sign_in empty_inbox_user
    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select ".fp-empty-state", count: 1
    refute_select "[data-flat-pack--chat-layout-target=sidebar]"
    assert_select ".fp-empty-state h3", text: "No messages"
    assert_select ".fp-empty-state p",
                  text: "They show up when you contact a site, when someone contacts you, " \
                        "or when someone starts a conversation with you."
    refute_includes response.body, "Nothing here yet."
    refute_includes response.body, "No unread messages right now"
  end

  test "unread only with nothing unread shows the unread empty state" do
    user = empty_inbox_user
    Current.actor = @staff
    group = RecordingStudioMessages.create_group(
      DummyCatalog.support_mount_recording,
      title: "Already opened",
      actor: @staff
    )
    grant_view!(group, user)
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Hello",
      actor: @staff,
      notify: false
    )
    RecordingStudioMessages.mark_read(group_recording: group, actor: user)

    sign_in user
    get recording_studio_messages.my_messages_path(unread: 1)

    assert_response :success
    assert_select ".fp-empty-state", count: 1
    refute_select "[data-flat-pack--chat-layout-target=sidebar]"
    assert_select ".fp-empty-state h3", text: "No unread messages right now"
    assert_select ".fp-empty-state p",
                  text: "They show up when you contact a site, when someone contacts you, " \
                        "or when someone starts a conversation with you."
    refute_includes response.body, "Nothing here yet."
    refute_select ".fp-empty-state h3", text: "No messages"
  end

  test "stranger cannot open a conversation from my messages" do
    stranger = User.create!(
      email: "my-stranger-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Pat Stranger",
      confirmed_at: Time.current
    )

    sign_in stranger
    get recording_studio_messages.my_message_path(DummyCatalog.support_group_recording)

    assert_redirected_to "/"
  end

  private

  def empty_inbox_user
    User.create!(
      email: "empty-inbox-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Empty Inbox",
      confirmed_at: Time.current
    )
  end

  def seeded_unread_conversation(title, notify: false)
    group = RecordingStudioMessages.create_group(
      DummyCatalog.support_mount_recording,
      title: title,
      actor: @staff
    )
    grant_view!(group, @customer)
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "#{title} body",
      actor: @staff,
      notify: notify,
      url: "/my_messages"
    )
    perform_notify_jobs if notify
    group
  end

  def notice_for(group)
    RecordingStudioNotifications::Notification.where(
      notification_type: %w[message_received message_received_personal],
      recipient: @customer
    ).find { |note| note.metadata["message_group_id"] == group.id }
  end

  def grant_view!(recording, actor)
    result = RecordingStudioAccessible.grant_access(
      recording: recording,
      actor: actor,
      role: :view,
      manager_actor: @staff
    )
    raise result.error if result.failure?
  end

  def stamp_role!(recording, actor, role)
    access_recording = RecordingStudioAccessible.access_recordings_for_actor(
      recording: recording,
      actor: actor
    ).first
    RecordingStudio::Access.unscoped.where(id: access_recording.recordable_id).update_all(role: role)
  end

  def stamp_last_message_at!(recording, time)
    RecordingStudioMessages::MessageGroup.unscoped.where(id: recording.recordable_id).update_all(
      last_message_at: time
    )
  end

  def stream_html(target)
    Nokogiri::HTML.fragment(response.body).at_css("turbo-stream[target='#{target}']")&.inner_html.to_s
  end
end
