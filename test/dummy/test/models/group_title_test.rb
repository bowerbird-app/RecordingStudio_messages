# frozen_string_literal: true

require "test_helper"

class GroupTitleTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @previous_actor = Current.actor
    @previous_centers = RecordingStudioMessages.configuration.message_centers.dup
    @previous_resolver = RecordingStudioMessages.configuration.public_contact_recipient_resolver
    @viewer = user("Viewer")
    Current.actor = @viewer
    @jane = user("Jane", name: nil)
    RecordingStudioUser.record_profile!(@jane, first_name: "Jane", last_name: "Doe", time_zone: "UTC")
    @staff = user("Staff")
    @short = user("Jane")
    @alpha = user("A")
    @bravo = user("B")
    @workspace = Workspace.create!(name: "Titles #{SecureRandom.hex(3)}")
    @root = RecordingStudio.create_root_recording!(@workspace, actor: @viewer)
    raise_result RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @viewer)
    @members = @root.ensure_message_mount("support", actor: @viewer)
    mailbox = Mailbox.create!(name: "Titles mailbox #{SecureRandom.hex(3)}")
    mailbox_recording = RecordingStudio.record!(
      action: "created",
      recordable: mailbox,
      root_recording: @root,
      parent_recording: @root,
      actor: @staff
    ).recording
    @inherited = mailbox_recording.ensure_message_mount("inbox", actor: @staff)
  end

  teardown do
    RecordingStudioMessages.configuration.message_centers.replace(@previous_centers)
    RecordingStudioMessages.configuration.public_contact_recipient_resolver = @previous_resolver
    Current.actor = @previous_actor
  end

  test "a signed-in contact with a profile name is named against the viewer" do
    group = inherited_contact(@jane, recipient: @viewer)

    assert_nil group.recordable.title
    assert_equal "Jane Doe x Viewer", title_for(group, @viewer)
    assert_equal "Viewer x Jane Doe", title_for(group, @jane)
  end

  test "the other person comes first for each viewer" do
    raise_result RecordingStudioAccessible.grant_access(
      recording: @root, actor: @staff, role: :edit, manager_actor: @viewer
    )
    group = members_conversation(@staff, recipients: [ @short ], body: "Hello Jane.")

    assert_equal "Jane x Staff", title_for(group, @staff)
    assert_equal "Staff x Jane", title_for(group, @short)
  end

  test "three people keep the viewer in the remainder" do
    group = members_conversation(@viewer, recipients: [ @alpha, @bravo ], body: "All three.")

    assert_equal "A, B +1", title_for(group, @viewer)
    assert_equal "Viewer, A +1", title_for(group, @bravo)
  end

  test "a message center rule overrides and nil falls through" do
    group = members_conversation(@viewer, recipients: [ @staff ], body: "Notes.")
    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      group_title: ->(_group, _viewer) { "Front desk" }
    )

    assert_equal "Front desk", title_for(group, @viewer)

    RecordingStudioMessages.register_message_center(
      :support,
      parent_type: "Workspace",
      group_title: ->(_group, _viewer) { nil }
    )

    assert_equal "Staff x Viewer", title_for(group, @viewer)
  end

  test "a stored rename wins and a blank rename returns to the computed name" do
    group = members_conversation(@viewer, recipients: [ @staff ], body: "Notes.")
    group = RecordingStudioMessages.rename_group(group_recording: group, title: "Launch notes", actor: @viewer)

    assert_equal "Launch notes", group.recordable.title
    assert_equal "Launch notes", title_for(group, @viewer)

    group = RecordingStudioMessages.rename_group(group_recording: group, title: "   ", actor: @viewer)

    assert_nil group.recordable.title
    assert_equal "Staff x Viewer", title_for(group, @viewer)
  end

  test "notifications use the computed title for each recipient" do
    group = members_conversation(@viewer, recipients: [ @staff ], body: "The proof is in.")

    assert_equal "Viewer x Staff", notice_conversation(@staff)

    RecordingStudioMessages.send_message(group_recording: group, body: "Got it.", actor: @staff)
    perform_notify_jobs

    assert_equal "Staff x Viewer", notice_conversation(@viewer)
  end

  private

  def title_for(group, viewer)
    RecordingStudioMessages::GroupTitle.for(group, viewer: viewer)
  end

  def user(label, name: label)
    User.create!(
      email: "#{label.downcase}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: name,
      confirmed_at: Time.current
    )
  end

  def members_conversation(actor, recipients:, body:)
    RecordingStudioMessages.create_group(
      @members, actor: actor, recipients: recipients, body: body
    ).tap { perform_notify_jobs }
  end

  def inherited_contact(contact, recipient:)
    RecordingStudioMessages.configuration.public_contact_recipient_resolver = lambda { |mount_recording:, actor:|
      next [] if mount_recording.blank? || actor.blank?

      [ recipient ]
    }
    group = RecordingStudioMessages.create_group(@inherited, actor: contact)
    raise_result RecordingStudioAccessible.grant_access(
      recording: group, actor: contact, role: :edit, manager_actor: @viewer
    )
    RecordingStudioMessages.send_message(group_recording: group, body: "Hello from Jane.", actor: contact, notify: false)
    group
  end

  def notice_conversation(recipient)
    RecordingStudioNotifications::Notification.where(recipient: recipient).order(:created_at).last&.params&.dig("conversation")
  end

  def raise_result(result)
    raise result.error if result.failure?
  end
end
