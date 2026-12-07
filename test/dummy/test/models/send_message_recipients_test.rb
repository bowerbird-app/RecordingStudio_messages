# frozen_string_literal: true

require "test_helper"

class SendMessageRecipientsTest < ActiveSupport::TestCase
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
    @extra = User.create!(
      email: "extra-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Extra Guest"
    )
    @stranger = User.create!(
      email: "stranger-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "No Access"
    )
    @workspace = Workspace.create!(name: "Recipients #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(@workspace, actor: @staff)
    RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @staff)
    @mount = @root.ensure_message_mount("support", actor: @staff)
    @group = RecordingStudioMessages.create_group(@mount, title: "Named people", actor: @staff)
    grant!(@customer)
    grant!(@extra)
  end

  test "named recipients are notified and other granted actors are not" do
    notify_send(
      group_recording: @group,
      body: "Only Casey.",
      actor: @staff,
      recipients: [@customer]
    )

    assert_notified @customer
    refute_notified @extra
    refute_notified @staff
  end

  test "a named actor without view access is dropped" do
    notify_send(
      group_recording: @group,
      body: "No strangers.",
      actor: @staff,
      recipients: [@customer, @stranger]
    )

    assert_notified @customer
    refute_notified @stranger
    refute_notified @extra
  end

  test "the sender is excluded even when named" do
    notify_send(
      group_recording: @group,
      body: "Not me.",
      actor: @staff,
      recipients: [@staff, @customer]
    )

    assert_notified @customer
    refute_notified @staff
  end

  test "omitting recipients keeps today's granted-actor fan-out" do
    notify_send(
      group_recording: @group,
      body: "Everyone else.",
      actor: @staff
    )

    assert_notified @customer
    assert_notified @extra
    refute_notified @staff
  end

  test "an explicit empty recipients list notifies nobody" do
    notify_send(
      group_recording: @group,
      body: "Silence.",
      actor: @staff,
      recipients: []
    )

    refute_notified @customer
    refute_notified @extra
    refute_notified @staff
  end

  private

  def notify_send(**kwargs)
    RecordingStudioMessages.send_message(**kwargs).tap { perform_notify_jobs }
  end

  def grant!(actor)
    result = RecordingStudioAccessible.grant_access(
      recording: @group,
      actor: actor,
      role: :edit,
      manager_actor: @staff
    )
    raise result.error if result.failure?
  end

  def assert_notified(actor)
    assert notice_for(actor), "#{actor.name} should be notified"
  end

  def refute_notified(actor)
    assert_nil notice_for(actor), "#{actor.name} should not be notified"
  end

  def notice_for(actor)
    RecordingStudioNotifications::Notification.find_by(recipient: actor)
  end
end
