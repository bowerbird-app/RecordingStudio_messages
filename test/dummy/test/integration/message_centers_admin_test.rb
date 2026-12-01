# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class MessageCentersAdminTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  SECRET_BODY = "Secret contact body that must stay hidden"
  HERO_BODY = "The homepage hero feels a bit loud. Can we calm it down?"

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @customer = User.find_by!(email: "casey@example.com")
    sign_in @staff
  end

  test "site admin opens the message centers section" do
    get recording_studio_admin_admin.section_path("message_centers")

    assert_response :success
    assert_includes response.body, "Message centers"
    assert_includes response.body, "Every place people talk on this site."
    assert_includes response.body, "Messages sent"
    assert_includes response.body, "Conversations"
    assert_includes response.body, "Contact requests"
    assert_includes response.body, "Contact request status"

    get recording_studio_admin_admin.section_widget_path(
      "message_centers", "widgets.message_centers.messages_sent"
    )

    assert_response :success
  end

  test "message centers list parent access and conversation counts" do
    tag_support_conversation
    table = table_body("message_centers")

    assert_includes table, "Studio Workspace"
    assert_includes table, "Workspace"
    assert_includes table, "Site mailbox"
    assert_includes table, "Mailbox"
    assert_includes table, "support"
    assert_includes table, "inbox"
    assert_includes table, "Members"
    assert_includes table, "Inherited"
    assert_includes table, "Yes"
    assert_includes table, "No"
    assert_includes table, "Open"
    assert_row_count("Studio Workspace", conversation_count(DummyCatalog.support_mount_recording))
    assert_row_count("Site mailbox", conversation_count(DummyCatalog.inbox_mount_recording))
  end

  test "message center filters narrow the list" do
    table_body("message_centers", center_key: "inbox")

    assert_row "Site mailbox"
    refute_row "Studio Workspace"

    table_body("message_centers", access: "Inherited")

    assert_row "Site mailbox"
    refute_row "Studio Workspace"

    table_body("message_centers", public_contact: "Yes")

    assert_row "Site mailbox"
    refute_row "Studio Workspace"

    table_body("message_centers", parent_type: "Mailbox")

    assert_row "Site mailbox"
    refute_row "Studio Workspace"
  end

  test "conversations list counts tags and an open link without message text" do
    tag_support_conversation
    group = DummyCatalog.support_group_recording
    table = table_body("conversations")

    assert_includes table, "Studio help"
    assert_includes table, "Launch notes"
    assert_includes table, "Site inbox"
    assert_includes table, "Open conversation"
    assert_includes table, "brand"
    assert_includes table, "support"
    assert_includes table, "inbox"
    refute_includes table, HERO_BODY
    assert_row_count("Studio help", people_count(group))
    assert_row_count("Studio help", message_count(group))
    assert_select "a[href=?]", "/recording_studio_messages/message_groups/#{group.id}", text: "Open"

    page = screen_body("conversations")

    assert_includes page, "Message text is not shown here."
  end

  test "conversation filters and sort stay on the conversation list" do
    table_body("conversations", search: "Launch")

    assert_row "Launch notes"
    refute_row "Studio help"

    active_on = DummyCatalog.support_group_recording.recordable.last_message_at.to_date.iso8601
    table_body("conversations", start_date: active_on, end_date: active_on)

    assert_row "Studio help"
    refute_row "Open conversation"

    table_body("conversations", start_date: "1999-01-01", end_date: "1999-01-02")

    refute_row "Studio help"
    refute_row "Launch notes"

    table_body("conversations", message_center: DummyCatalog.inbox_mount_recording.id)

    assert_row "Site inbox"
    refute_row "Studio help"

    sorted = table_body("conversations", sort: "title", direction: "asc")

    assert_operator sorted.index("Launch notes"), :<, sorted.index("Studio help")
  end

  test "contact requests list name email status and dates without the body" do
    pending = create_intent(name: "Pat Writer", email: "pat@example.com", expires_at: 1.day.from_now)
    create_intent(name: "Old Writer", email: "old@example.com", expires_at: 1.day.ago)
    create_intent(
      name: "Done Writer", email: "done@example.com", expires_at: 1.day.ago,
      message_group_id: DummyCatalog.support_group_recording.id, body: nil
    )
    table = table_body("contact_requests", sort: "submitted_name", direction: "asc")

    assert_includes table, "Pat Writer"
    assert_includes table, "pat@example.com"
    assert_includes table, "Pending"
    assert_includes table, "Old Writer"
    assert_includes table, "Expired"
    assert_includes table, "Done Writer"
    assert_includes table, "Converted"
    assert_includes table, "support"
    assert_includes table, pending.created_at.year.to_s
    refute_includes table, SECRET_BODY
  end

  test "a non admin cannot open message center screens" do
    sign_in @customer

    get recording_studio_admin_admin.section_path("message_centers")

    assert_response :forbidden

    get recording_studio_admin_admin.screen_path("conversations")

    assert_response :forbidden

    get recording_studio_admin_admin.screen_path("contact_requests")

    assert_response :forbidden
  end

  private

  def screen_body(key)
    get recording_studio_admin_admin.screen_path(key)
    assert_response :success
    response.body
  end

  def table_body(screen_key, **params)
    path = recording_studio_admin_admin.screen_table_path(screen_key)
    query = params.to_query
    path = "#{path}?#{query}" if query.present?
    get path, headers: { "Turbo-Frame" => "screen-table" }
    assert_response :success
    response.body
  end

  def assert_row(label)
    assert row_for(label), "expected a row for #{label}"
  end

  def refute_row(label)
    assert_nil row_for(label), "expected no row for #{label}"
  end

  def assert_row_count(label, count)
    row = row_for(label)
    assert row, "expected a row for #{label}"
    assert_includes row.text, count.to_s
  end

  def row_for(label)
    css_select("tr").find { |entry| entry.text.include?(label) }
  end

  def conversation_count(mount)
    RecordingStudio::Recording.kept.where(
      parent_recording_id: mount.id,
      recordable_type: RecordingStudioMessages::MESSAGE_GROUP_TYPE
    ).count
  end

  def message_count(group)
    RecordingStudio::Recording.kept.where(
      parent_recording_id: group.id,
      recordable_type: RecordingStudioMessages::MESSAGE_TYPE
    ).count
  end

  def people_count(group)
    RecordingStudio::Recording.kept.where(
      parent_recording_id: group.id,
      recordable_type: "RecordingStudio::Access"
    ).count
  end

  def tag_support_conversation
    RecordingStudioMessages::Services::MessageGroupTags.tag(
      DummyCatalog.support_group_recording,
      key: "brand",
      recording: RecordingStudio.root_recording_for(DummyCatalog.studio_workspace)
    )
  end

  def create_intent(name:, email:, expires_at:, message_group_id: nil, body: SECRET_BODY)
    RecordingStudioMessages::PublicContactIntent.create!(
      mount_recording_id: DummyCatalog.support_mount_recording.id,
      user_id: @customer.id,
      otp_challenge_id: SecureRandom.uuid,
      email: email,
      submitted_name: name,
      body: body,
      expires_at: expires_at,
      message_group_id: message_group_id
    )
  end
end
