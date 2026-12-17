# frozen_string_literal: true

require "test_helper"

class NotifyGrantedActorsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @staff = User.create!(
      email: "staff-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Ada Staff"
    )
    @customer = User.create!(
      email: "customer-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Casey Patron"
    )
    @workspace = Workspace.create!(name: "Notify #{SecureRandom.hex(4)}")
    @ticket_root = RecordingStudio.create_root_recording!(@workspace, actor: @staff)
    RecordingStudioAccessible.bootstrap_owner_access!(recording: @ticket_root, actor: @staff)
    @mount = @ticket_root.ensure_message_mount("support", actor: @staff)
    @group = RecordingStudioMessages.create_group(@mount, title: "Root filing", actor: @staff)
    result = RecordingStudioAccessible.grant_access(
      recording: @group,
      actor: @customer,
      role: :edit,
      manager_actor: @staff
    )
    raise result.error if result.failure?

    @admin_root_recordable = AdminRoot.create!(name: "Notify Admin #{SecureRandom.hex(4)}")
    @admin_root = RecordingStudio.create_root_recording!(@admin_root_recordable, actor: @staff)
    RecordingStudioAccessible.bootstrap_owner_access!(recording: @admin_root, actor: @staff)
  end

  teardown do
    RecordingStudioMessages.configuration.admin_notification_root = nil
  end

  test "default files every recipient under the ticket root" do
    RecordingStudioMessages.configuration.admin_notification_root = nil

    notify_send(
      group_recording: @group,
      body: "Default filing stays on the ticket.",
      actor: @customer,
      url: "/staff/message_center"
    )

    staff_note = last_message_received_for(@staff)
    assert_equal @ticket_root.id, staff_note.root_recording_id
    assert_equal @staff, staff_note.recipient
    assert_equal @group.id, staff_note.recording_id
    assert_equal "recording_studio.messages.notices.title", staff_note.title_key
    assert_equal "recording_studio.messages.notices.body", staff_note.body_key
    assert_equal "Root filing", staff_note.params["conversation"]
    assert_equal "Default filing stays on the ticket.", staff_note.params["body"]
    assert_equal "New message", staff_note.title
    assert_equal "Default filing stays on the ticket.", staff_note.body
  end

  test "opted-in staff recipient is filed under the admin root" do
    RecordingStudioMessages.configuration.admin_notification_root = @admin_root
    ops = staff_outside_workspace

    notify_send(
      group_recording: @group,
      body: "Staff should see this in Admin.",
      actor: @customer,
      url: "/admin/support/messages?group_id=#{@group.id}"
    )

    staff_note = last_staff_for(ops)
    assert_equal @admin_root.id, staff_note.root_recording_id
    assert_nil staff_note.recording_id
    assert_equal "Root filing", staff_note.body
    refute_includes staff_note.body.to_s, "Staff should see this in Admin."
    assert_equal @group.id, staff_note.metadata["message_group_id"]
    assert_equal @ticket_root, @group.root_recording
    assert_equal 0, message_received_count(ops)
  end

  test "a member who can view the workspace stays on the ticket root when admin filing is on" do
    RecordingStudioMessages.configuration.admin_notification_root = @admin_root
    member = User.create!(
      email: "member-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Workspace Member"
    )
    grant_root!(member)
    grant_group!(member)

    notify_send(
      group_recording: @group,
      body: "Members keep the workspace inbox.",
      actor: @staff,
      url: "/inbox"
    )

    member_note = last_message_received_for(member)
    assert_equal member, member_note.recipient
    assert_equal @ticket_root.id, member_note.root_recording_id
    refute_equal @admin_root.id, member_note.root_recording_id
    assert_equal @group.id, member_note.recording_id
    assert_equal "Members keep the workspace inbox.", member_note.body
    assert_equal "/inbox", member_note.url
  end

  test "a recipient who can view the workspace and the admin root keeps the workspace notice" do
    RecordingStudioMessages.configuration.admin_notification_root = @admin_root
    ops = staff_outside_workspace
    guest = User.create!(
      email: "guest-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Extra Guest"
    )
    grant_group!(guest)
    assert RecordingStudioAccessible.authorized?(actor: @staff, recording: @ticket_root, role: :view)
    assert RecordingStudioAccessible.authorized?(actor: @staff, recording: @admin_root, role: :view)
    refute RecordingStudioAccessible.authorized?(actor: ops, recording: @ticket_root, role: :view)
    assert RecordingStudioAccessible.authorized?(actor: ops, recording: @admin_root, role: :view)

    access_calls = 0
    root_checks = 0
    original_access = RecordingStudioAccessible.method(:actors_with_access)
    original_authorized = RecordingStudioAccessible.method(:authorized?)

    RecordingStudioAccessible.stub(:actors_with_access, lambda { |**kwargs|
      access_calls += 1 if kwargs[:recording] == @ticket_root
      original_access.call(**kwargs)
    }) do
      RecordingStudioAccessible.stub(:authorized?, lambda { |**kwargs|
        root_checks += 1 if kwargs[:recording] == @ticket_root
        original_authorized.call(**kwargs)
      }) do
        notify_send(
          group_recording: @group,
          body: "Workspace bell keeps this.",
          actor: @customer,
          url: "/inbox"
        )
      end
    end

    assert_equal 1, access_calls
    assert_equal 0, root_checks

    workspace_note = last_message_received_for(@staff)
    assert_equal @staff, workspace_note.recipient
    assert_equal @ticket_root.id, workspace_note.root_recording_id
    refute_equal @admin_root.id, workspace_note.root_recording_id
    assert_equal @group.id, workspace_note.recording_id
    assert_equal "Workspace bell keeps this.", workspace_note.body
    assert_equal "/inbox", workspace_note.url
    assert_equal 0, staff_count(@staff)

    staff_note = last_staff_for(ops)
    assert_equal "message_received_staff", staff_note.notification_type
    assert_equal @admin_root.id, staff_note.root_recording_id
    assert_nil staff_note.recording_id
    assert_equal "Root filing", staff_note.body
    refute_includes staff_note.body.to_s, "Workspace bell keeps this."
    assert_equal 0, message_received_count(ops)

    guest_note = last_personal_for(guest)
    assert_nil guest_note.root_recording_id
    assert_equal "Workspace bell keeps this.", guest_note.body
    assert_equal 0, message_received_count(guest)
    assert_equal 0, staff_count(guest)
  end

  test "admin root notice omits the message text" do
    RecordingStudioMessages.configuration.admin_notification_root = @admin_root
    ops = staff_outside_workspace
    secret = "Quiet line #{SecureRandom.hex(4)} stays off the admin copy."

    notify_send(
      group_recording: @group,
      body: secret,
      actor: @customer,
      url: "/admin/support/messages?group_id=#{@group.id}"
    )

    staff_note = last_staff_for(ops)
    assert_equal @admin_root.id, staff_note.root_recording_id
    assert_nil staff_note.recording_id
    assert_equal "recording_studio.messages.notices.staff_body", staff_note.body_key
    assert_nil staff_note.params["body"]
    assert_equal "Root filing", staff_note.body
    refute_includes staff_note.body.to_s, secret
    refute_includes staff_note.params.values.map(&:to_s).join, secret
    refute_includes staff_note.title.to_s, secret
    assert_equal "recording_studio.messages.notices.title", staff_note.title_key
    assert_equal "Root filing", staff_note.params["conversation"]
    assert_equal "New message", staff_note.title

    RecordingStudioMessages.mark_read(group_recording: @group, actor: ops)
    assert staff_note.reload.read_at
  end

  test "blank body notify copy uses the reference title" do
    RecordingStudioMessages.configuration.admin_notification_root = nil
    page = RecordingStudio.record!(
      action: "created",
      recordable: Page.create!(title: "Brand notes"),
      root_recording: @ticket_root,
      parent_recording: @ticket_root,
      actor: @staff
    ).recording

    notify_send(
      group_recording: @group,
      body: "",
      actor: @staff,
      references: [{ recording_id: page.id, title: "Brand notes", url: "/pages/#{page.id}" }],
      url: "/inbox"
    )

    customer_note = last_personal_for(@customer)
    assert_equal "Brand notes", customer_note.body
    assert_equal "", RecordingStudioMessages.message_recordings(@group).last.recordable.body
  end

  test "callable admin_notification_root files staff under the returned recording" do
    RecordingStudioMessages.configuration.admin_notification_root = -> { @admin_root }
    ops = staff_outside_workspace

    notify_send(
      group_recording: @group,
      body: "Resolver points at Admin.",
      actor: @customer
    )

    staff_note = last_staff_for(ops)
    assert_equal @admin_root.id, staff_note.root_recording_id
    assert_equal "Root filing", staff_note.body
    refute_includes staff_note.body.to_s, "Resolver points at Admin."
  end

  test "a guest gets one personal notice and a member keeps the workspace notice" do
    member = User.create!(
      email: "member-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Workspace Member"
    )
    grant_root!(member)
    grant_group!(member)
    extra_guest = User.create!(
      email: "guest-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Extra Guest"
    )
    grant_group!(extra_guest)
    access_calls = 0
    root_checks = 0
    original_access = RecordingStudioAccessible.method(:actors_with_access)
    original_authorized = RecordingStudioAccessible.method(:authorized?)

    RecordingStudioAccessible.stub(:actors_with_access, lambda { |**kwargs|
      access_calls += 1 if kwargs[:recording] == @ticket_root
      original_access.call(**kwargs)
    }) do
      RecordingStudioAccessible.stub(:authorized?, lambda { |**kwargs|
        root_checks += 1 if kwargs[:recording] == @ticket_root
        original_authorized.call(**kwargs)
      }) do
        notify_send(
          group_recording: @group,
          body: "The proof is ready.",
          actor: @staff,
          url: "/staff/message_center"
        )
      end
    end

    assert_equal 1, access_calls
    assert_equal 0, root_checks

    guest_note = last_personal_for(@customer)
    assert_equal 1, personal_count(@customer)
    assert_equal 0, message_received_count(@customer)
    assert_nil guest_note.root_recording_id
    assert_equal @group.id.to_s, guest_note.thread_key
    assert_equal "recording_studio.messages.notices.title", guest_note.title_key
    assert_equal "recording_studio.messages.notices.body", guest_note.body_key
    assert_equal "Root filing", guest_note.params["conversation"]
    assert_equal "The proof is ready.", guest_note.params["body"]
    assert_equal "New message", guest_note.title
    assert_equal "The proof is ready.", guest_note.body
    assert_equal guest_path, guest_note.url
    refute_includes guest_note.title.to_s, @workspace.name
    refute_includes guest_note.body.to_s, @workspace.name

    extra_note = last_personal_for(extra_guest)
    assert_equal guest_path, extra_note.url
    assert_equal 1, personal_count(extra_guest)

    member_note = last_message_received_for(member)
    assert_equal @ticket_root.id, member_note.root_recording_id
    assert_equal @group.id, member_note.recording_id
    assert_equal "/staff/message_center", member_note.url
    assert_equal "The proof is ready.", member_note.body
    assert_equal 0, personal_count(member)

    inbox = inbox_for(@customer, @admin_root)
    assert_includes inbox.map(&:id), guest_note.id
    assert_equal [guest_note.id], inbox.map(&:id)
  end

  test "older notifications keeps every recipient on the workspace notice" do
    RecordingStudioMessages.stub(:personal_notices_supported?, false) do
      notify_send(
        group_recording: @group,
        body: "Legacy filing.",
        actor: @staff,
        url: "/staff/message_center"
      )
    end

    note = last_message_received_for(@customer)
    assert_equal @ticket_root.id, note.root_recording_id
    assert_equal @group.id, note.recording_id
    assert_equal "/staff/message_center", note.url
    assert_equal 0, personal_count(@customer)
  end

  test "older notifications keep a workspace member on the ticket and outside staff on the admin root" do
    RecordingStudioMessages.configuration.admin_notification_root = @admin_root
    ops = staff_outside_workspace
    guest = User.create!(
      email: "legacy-guest-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Legacy Guest"
    )
    grant_group!(guest)

    RecordingStudioMessages.stub(:personal_notices_supported?, false) do
      notify_send(
        group_recording: @group,
        body: "Legacy filing.",
        actor: @customer,
        url: "/staff/message_center"
      )
    end

    member_note = last_message_received_for(@staff)
    assert_equal @ticket_root.id, member_note.root_recording_id
    assert_equal @group.id, member_note.recording_id
    assert_equal "Legacy filing.", member_note.body
    assert_equal 0, staff_count(@staff)

    staff_note = last_staff_for(ops)
    assert_equal @admin_root.id, staff_note.root_recording_id
    assert_nil staff_note.recording_id
    assert_equal "Root filing", staff_note.body
    refute_includes staff_note.body.to_s, "Legacy filing."
    assert_equal 0, message_received_count(ops)

    guest_note = last_message_received_for(guest)
    assert_equal @ticket_root.id, guest_note.root_recording_id
    assert_equal @group.id, guest_note.recording_id
    assert_equal 0, personal_count(guest)
    assert_equal 0, staff_count(guest)
  end

  test "ticket and personal notices store a truncated preview" do
    long_line = "a" * 200
    expected = "#{'a' * 117}..."

    notify_send(
      group_recording: @group,
      body: long_line,
      actor: @customer,
      url: "/inbox"
    )

    staff_note = last_message_received_for(@staff)
    assert_equal "recording_studio.messages.notices.body", staff_note.body_key
    assert_equal expected, staff_note.params["body"]
    assert_equal expected, staff_note.body
    assert_equal long_line, RecordingStudioMessages.message_recordings(@group).last.recordable.body

    notify_send(
      group_recording: @group,
      body: long_line,
      actor: @staff,
      url: "/inbox"
    )

    personal = last_personal_for(@customer)
    assert_equal "recording_studio.messages.notices.body", personal.body_key
    assert_equal expected, personal.params["body"]
    assert_equal expected, personal.body
  end

  test "a blank stored title notifies each person with their computed name" do
    RecordingStudioMessages::MessageGroup.where(id: @group.recordable_id).update_all(title: "   ")
    @group.reload

    notify_send(
      group_recording: @group,
      body: "No name on this one.",
      actor: @customer
    )

    staff_note = last_message_received_for(@staff)
    assert_equal "recording_studio.messages.notices.title", staff_note.title_key
    assert_equal "Casey Patron x Ada Staff", staff_note.params["conversation"]
    assert_equal "New message", staff_note.title
    assert_equal "No name on this one.", staff_note.params["body"]
  end

  test "french render uses the dummy title and the passthrough body" do
    notify_send(
      group_recording: @group,
      body: "The proof is ready.",
      actor: @customer
    )

    staff_note = last_message_received_for(@staff)
    I18n.with_locale(:fr) do
      assert_equal "Nouveau message", staff_note.title
      assert_equal "The proof is ready.", staff_note.body
    end
    assert_equal "recording_studio.messages.notices.body", staff_note.body_key
  end

  test "registered notification types resolve in english" do
    assert_notification_types_valid(locales: [:en])
  end

  test "create_group rejects an unregistered notification type before it writes" do
    assert_no_difference -> { RecordingStudio::Recording.count } do
      error = assert_raises(ArgumentError) do
        RecordingStudioMessages.create_group(
          @mount,
          actor: @customer,
          title: "Nope",
          notification_type: :not_a_real_type
        )
      end

      assert_equal "notification type :not_a_real_type is not registered", error.message
    end
  end

  test "send_message rejects an unregistered notification type before it writes" do
    assert_no_difference -> { RecordingStudioMessages.message_recordings(@group).count } do
      error = assert_raises(ArgumentError) do
        notify_send(
          group_recording: @group,
          body: "Should not land",
          actor: @customer,
          notification_type: :not_a_real_type
        )
      end

      assert_equal "notification type :not_a_real_type is not registered", error.message
    end
  end

  test "send_message rejects a notification type that does not declare the notice params" do
    register_host_type(:host_message, params: [:body])

    error = assert_raises(ArgumentError) do
      notify_send(
        group_recording: @group,
        body: "Should not land",
        actor: @customer,
        notification_type: :host_message
      )
    end

    assert_equal "notification type :host_message must declare params conversation and body", error.message
    assert_equal 0, RecordingStudioMessages.message_recordings(@group).count
  end

  test "a caller notification type replaces the audience default and keeps the same params" do
    RecordingStudioMessages.configuration.admin_notification_root = @admin_root
    register_host_type(:host_message)

    notify_send(
      group_recording: @group,
      body: "Use the caller type.",
      actor: @customer,
      notification_type: :host_message
    )

    staff_note = assert_notified(
      :host_message,
      recipient: @staff,
      params: { conversation: "Root filing", body: "Use the caller type." }
    )
    assert_equal @ticket_root.id, staff_note.root_recording_id
    assert_equal @group.id, staff_note.recording_id
    assert_equal "New message", staff_note.title
    assert_equal "Use the caller type.", staff_note.body
    assert_equal 0, message_received_count(@staff)
    assert_equal 0, staff_count(@staff)

    notify_send(
      group_recording: @group,
      body: "Guest copy too.",
      actor: @staff,
      notification_type: :host_message
    )

    guest_note = assert_notified(
      :host_message,
      recipient: @customer,
      params: { conversation: "Root filing", body: "Guest copy too." }
    )
    assert_nil guest_note.root_recording_id
    assert_equal 0, personal_count(@customer)
  end

  test "a caller notification type still leaves the team inbox copy without the line" do
    RecordingStudioMessages.configuration.admin_notification_root = @admin_root
    ops = staff_outside_workspace
    register_host_type(:host_message)
    secret = "Quiet line #{SecureRandom.hex(4)} stays off the team copy."

    notify_send(
      group_recording: @group,
      body: secret,
      actor: @customer,
      notification_type: :host_message
    )

    staff_note = last_staff_for(ops)
    assert_equal "message_received_staff", staff_note.notification_type
    assert_equal @admin_root.id, staff_note.root_recording_id
    assert_nil staff_note.recording_id
    refute_includes staff_note.params.values.map(&:to_s).join, secret
    assert_equal 0, RecordingStudioNotifications::Notification.where(
      notification_type: "host_message",
      recipient: ops
    ).count
  end

  test "personal email default follows whether that channel is registered" do
    type = RecordingStudioNotifications.notification_types[:message_received_personal]
    assert_equal %i[in_app email push], type.available_channels

    without_email = lambda { |name| name.to_sym == :in_app }
    with_email = lambda { |name| %i[in_app email].include?(name.to_sym) }

    RecordingStudioNotifications.channels.stub(:registered?, without_email) do
      RecordingStudioMessages.register_message_received_personal_type!
      assert_equal [:in_app],
                   RecordingStudioNotifications.notification_types[:message_received_personal].default_channels
    end

    RecordingStudioNotifications.channels.stub(:registered?, with_email) do
      RecordingStudioMessages.register_message_received_personal_type!
      assert_equal %i[in_app email],
                   RecordingStudioNotifications.notification_types[:message_received_personal].default_channels
    end
  ensure
    RecordingStudioMessages.register_message_received_personal_type!
  end

  private

  def notify_send(**kwargs)
    RecordingStudioMessages.send_message(**kwargs).tap { perform_notify_jobs }
  end

  def staff_outside_workspace
    person = User.create!(
      email: "ops-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Outside Staff"
    )
    grant_admin!(person)
    grant_group!(person)
    person
  end

  def grant_admin!(actor)
    result = RecordingStudioAccessible.grant_access(
      recording: @admin_root,
      actor: actor,
      role: :view,
      manager_actor: @staff
    )
    raise result.error if result.failure?
  end

  def grant_root!(actor)
    result = RecordingStudioAccessible.grant_access(
      recording: @ticket_root,
      actor: actor,
      role: :view,
      manager_actor: @staff
    )
    raise result.error if result.failure?
  end

  def grant_group!(actor)
    result = RecordingStudioAccessible.grant_access(
      recording: @group,
      actor: actor,
      role: :edit,
      manager_actor: @staff
    )
    raise result.error if result.failure?
  end

  def guest_path
    RecordingStudioMessages::Engine.routes.url_helpers.my_message_path(@group)
  end

  def inbox_for(recipient, root_recording)
    RecordingStudioNotifications::Services::InboxScope.relation(
      recipient: recipient,
      actor: recipient,
      root_recording: root_recording,
      inbox_scope: "current_root"
    ).to_a
  end

  def personal_count(recipient)
    RecordingStudioNotifications::Notification.where(
      notification_type: "message_received_personal",
      recipient: recipient
    ).count
  end

  def staff_count(recipient)
    RecordingStudioNotifications::Notification.where(
      notification_type: "message_received_staff",
      recipient: recipient
    ).count
  end

  def message_received_count(recipient)
    RecordingStudioNotifications::Notification.where(
      notification_type: "message_received",
      recipient: recipient
    ).count
  end

  def last_personal_for(recipient)
    RecordingStudioNotifications::Notification.where(
      notification_type: "message_received_personal",
      recipient: recipient
    ).order(:created_at).last
  end

  def last_message_received_for(recipient)
    RecordingStudioNotifications::Notification.where(
      notification_type: "message_received",
      recipient: recipient
    ).order(:created_at).last
  end

  def last_staff_for(recipient)
    RecordingStudioNotifications::Notification.where(
      notification_type: "message_received_staff",
      recipient: recipient
    ).order(:created_at).last
  end

  def register_host_type(key, params: RecordingStudioMessages::NOTICE_PARAMS)
    RecordingStudioNotifications.register_notification_type(
      key,
      label_key: "recording_studio.messages.notifications.message_received.label",
      description_key: "recording_studio.messages.notifications.message_received.description",
      title_key: "recording_studio.messages.notices.title",
      body_key: "recording_studio.messages.notices.body",
      trigger_key: "recording_studio.messages.notifications.message_received.trigger",
      params: params,
      sample_params: { conversation: "Brand notes", body: "The proof is ready." },
      scope: :optional_root,
      default_channels: [:in_app],
      available_channels: %i[in_app email]
    )
  end
end
