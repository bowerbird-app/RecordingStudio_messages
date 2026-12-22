# frozen_string_literal: true

require "test_helper"

class MessageCenterNotificationTypeTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @previous_centers = RecordingStudioMessages.configuration.message_centers.dup
    @staff = person("Ada Staff")
    @customer = person("Casey Patron")
    @workspace = Workspace.create!(name: "Center notices #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(@workspace, actor: @staff)
    raise_result RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @staff)
    @mount = @root.ensure_message_mount("support", actor: @staff)
    @group = RecordingStudioMessages.create_group(@mount, title: "Center filing", actor: @staff)
    grant_group!(@customer)
  end

  teardown do
    RecordingStudioMessages.configuration.message_centers.replace(@previous_centers)
    RecordingStudioMessages.register_message_received_reply_handler!
  end

  test "register_message_center stores notification_type and does not require the type yet" do
    entry = RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :support_message
    )

    assert_equal :support_message, entry.notification_type
    assert_equal :support_message,
                 RecordingStudioMessages::Services::MessageCenters.entry_for(@mount).notification_type
  end

  test "a parent-typed center notification_type is used on send_message" do
    register_center_type(:support_message)
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :support_message
    )

    notify_send(group_recording: @group, body: "Parent type wins.", actor: @customer)

    staff_note = last_notice_for(@staff, "support_message")
    assert_equal @root.id, staff_note.root_recording_id
    assert_equal @group.id, staff_note.recording_id
    assert_equal "Casey: Parent type wins.", staff_note.body
    assert_equal 0, notice_count(@staff, "message_received")
  end

  test "a key-only center notification_type is used on send_message" do
    register_center_type(:inbox_message)
    RecordingStudioMessages.configuration.message_centers.delete(["support", "Workspace"])
    RecordingStudioMessages.register_message_center(
      :support,
      notification_type: :inbox_message
    )

    notify_send(group_recording: @group, body: "Key only.", actor: @customer)

    staff_note = last_notice_for(@staff, "inbox_message")
    assert_equal @root.id, staff_note.root_recording_id
    assert_equal "Casey: Key only.", staff_note.body
    assert_equal 0, notice_count(@staff, "message_received")
  end

  test "create_group uses the center notification_type for the first message" do
    register_center_type(:support_message)
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :support_message
    )

    group = RecordingStudioMessages.create_group(
      @mount,
      actor: @staff,
      recipients: [@customer],
      body: "Started with the center type."
    )
    perform_notify_jobs

    guest_note = last_notice_for(@customer, "message_received_personal")
    assert_nil guest_note.root_recording_id
    staff_notes = notices_for(@staff, "support_message")
    assert_equal 0, staff_notes.count
    customer_workspace = notices_for(@customer, "support_message")
    assert_equal 0, customer_workspace.count
    assert_equal "Ada: Started with the center type.", guest_note.body
    assert_equal group.id.to_s, guest_note.metadata["message_group_id"].to_s
  end

  test "create_group files the center type for a recipient who can view the workspace" do
    register_center_type(:support_message)
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :support_message
    )
    member = person("Workspace Member")
    grant_root!(member)

    RecordingStudioMessages.create_group(
      @mount,
      actor: @staff,
      recipients: [member],
      body: "Member copy."
    )
    perform_notify_jobs

    member_note = last_notice_for(member, "support_message")
    assert_equal @root.id, member_note.root_recording_id
    assert_equal "Ada: Member copy.", member_note.body
    assert_equal 0, notice_count(member, "message_received")
  end

  test "an explicit notification_type overrides the message center type" do
    register_center_type(:support_message)
    register_center_type(:host_message, scope: :optional_root)
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :support_message
    )

    notify_send(
      group_recording: @group,
      body: "Caller type wins.",
      actor: @customer,
      notification_type: :host_message
    )

    staff_note = last_notice_for(@staff, "host_message")
    assert_equal @root.id, staff_note.root_recording_id
    assert_equal 0, notice_count(@staff, "support_message")
    assert_equal 0, notice_count(@staff, "message_received")

    notify_send(
      group_recording: @group,
      body: "Guest override too.",
      actor: @staff,
      notification_type: :host_message
    )

    guest_note = last_notice_for(@customer, "host_message")
    assert_nil guest_note.root_recording_id
    assert_equal 0, notice_count(@customer, "message_received_personal")
  end

  test "send_message falls back to message_received when the center declares no type" do
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      label: "Studio help"
    )

    notify_send(group_recording: @group, body: "Default type.", actor: @customer)

    staff_note = last_notice_for(@staff, "message_received")
    assert_equal @root.id, staff_note.root_recording_id
    assert_equal "Casey: Default type.", staff_note.body
  end

  test "outside participants still get message_received_personal when the center declares a type" do
    register_center_type(:support_message)
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :support_message
    )

    notify_send(group_recording: @group, body: "Guest stays personal.", actor: @staff)

    guest_note = last_notice_for(@customer, "message_received_personal")
    assert_nil guest_note.root_recording_id
    assert_equal "Ada: Guest stays personal.", guest_note.body
    assert_equal 0, notice_count(@customer, "support_message")
    assert_equal 0, notice_count(@customer, "message_received")
  end

  test "older notifications file the center type for every recipient" do
    register_center_type(:support_message)
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :support_message
    )

    RecordingStudioMessages.stub(:personal_notices_supported?, false) do
      notify_send(group_recording: @group, body: "Legacy center type.", actor: @staff)
    end

    guest_note = last_notice_for(@customer, "support_message")
    assert_equal @root.id, guest_note.root_recording_id
    assert_equal 0, notice_count(@customer, "message_received_personal")
    assert_equal 0, notice_count(@customer, "message_received")
  end

  test "send_message rejects an unregistered center notification_type before it writes" do
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :missing_center_type
    )

    assert_no_difference -> { RecordingStudioMessages.message_recordings(@group).count } do
      error = assert_raises(ArgumentError) do
        notify_send(group_recording: @group, body: "Should not land", actor: @customer)
      end

      assert_equal "notification type :missing_center_type is not registered", error.message
    end
  end

  test "a custom center notification_type registers the inbound reply handler" do
    register_center_type(:support_message)
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :support_message
    )

    assert RecordingStudioNotifications.replyable?(:support_message)

    notify_send(group_recording: @group, body: "Please reply.", actor: @staff)
    notice = last_notice_for(@customer, "message_received_personal")
    result = RecordingStudioNotifications.handle_reply(
      notification: notice,
      recipient: @customer,
      body: "On my way.",
      attachments: [],
      channel: "email",
      idempotency_key: SecureRandom.uuid
    )
    perform_notify_jobs

    assert result.ok?
    posted = RecordingStudioMessages.message_recordings(@group).last
    assert_equal "On my way.", posted.recordable.body
    staff_note = last_notice_for(@staff, "support_message")
    assert_equal "Casey: On my way.", staff_note.body
  end

  test "register_integration registers reply handlers for centers declared first" do
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      notification_type: :later_center_type
    )
    register_center_type(:later_center_type)
    RecordingStudioNotifications.reply_handlers.clear!
    RecordingStudioMessages.register_integration!

    assert RecordingStudioNotifications.replyable?(:later_center_type)
    assert RecordingStudioNotifications.replyable?(:message_received)
  end

  private

  def notify_send(**kwargs)
    RecordingStudioMessages.send_message(**kwargs).tap { perform_notify_jobs }
  end

  def person(name)
    User.create!(
      email: "#{name.parameterize}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: name
    )
  end

  def grant_group!(actor)
    raise_result RecordingStudioAccessible.grant_access(
      recording: @group,
      actor: actor,
      role: :edit,
      manager_actor: @staff
    )
  end

  def grant_root!(actor)
    raise_result RecordingStudioAccessible.grant_access(
      recording: @root,
      actor: actor,
      role: :view,
      manager_actor: @staff
    )
  end

  def raise_result(result)
    raise result.error if result.failure?
  end

  def register_center_type(key, scope: :root)
    RecordingStudioNotifications.register_notification_type(
      key,
      label_key: "recording_studio.messages.notifications.message_received.label",
      description_key: "recording_studio.messages.notifications.message_received.description",
      title_key: "recording_studio.messages.notices.title",
      body_key: "recording_studio.messages.notices.body",
      trigger_key: "recording_studio.messages.notifications.message_received.trigger",
      params: %i[conversation body],
      sample_params: { conversation: "Brand notes", body: "The proof is ready." },
      category: :messages,
      scope: scope,
      default_channels: [:in_app],
      available_channels: %i[in_app email]
    )
  end

  def notices_for(recipient, type)
    RecordingStudioNotifications::Notification.where(
      notification_type: type,
      recipient: recipient
    )
  end

  def notice_count(recipient, type)
    notices_for(recipient, type).count
  end

  def last_notice_for(recipient, type)
    notices_for(recipient, type).order(:created_at).last
  end
end
