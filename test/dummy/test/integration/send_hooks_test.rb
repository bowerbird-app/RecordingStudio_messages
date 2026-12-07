# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class SendHooksTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    @original_options = RecordingStudio.capability_options(:messages, for: Workspace)
    @staff = User.create!(
      email: "hooks-staff-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Hooks Staff"
    )
    @customer = User.create!(
      email: "hooks-customer-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Hooks Customer"
    )
    @extra = User.create!(
      email: "hooks-extra-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Hooks Extra"
    )
    @workspace = Workspace.create!(name: "Hooks #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(@workspace, actor: @staff)
    RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @staff)
    @mount = @root.ensure_message_mount("support", actor: @staff)
    @group = RecordingStudioMessages.create_group(@mount, title: "Hooks thread", actor: @staff)
    grant!(@customer)
    grant!(@extra)
  end

  teardown do
    restore_workspace_messages_options!
  end

  test "the service path uses the mount recipients resolver" do
    calls = []
    configure_hooks!(
      recipients: lambda { |message:, actor:, group:, mount:|
        calls << [message, actor, group, mount]
        [@customer]
      }
    )

    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Service resolver.",
      actor: @staff
    )
    perform_notify_jobs

    assert_equal 1, calls.size
    message, actor, group, mount = calls.first
    assert_equal "Service resolver.", message.recordable.body
    assert_equal @staff, actor
    assert_equal @group, group
    assert_equal @mount, mount
    assert_notified @customer
    refute_notified @extra
    refute_notified @staff
  end

  test "the controller path uses the mount recipients resolver and after_send" do
    recipient_calls = []
    after_calls = []
    configure_hooks!(
      recipients: lambda { |message:, actor:, group:, mount:|
        recipient_calls << [message, actor, group, mount]
        [@customer]
      },
      after_send: lambda { |message:, actor:, group:|
        after_calls << [message, actor, group]
      }
    )

    sign_in @staff
    post recording_studio_messages.message_group_messages_path(@group), params: {
      message: { body: "Controller hooks." }
    }
    perform_notify_jobs

    assert_response :redirect
    assert_equal 1, recipient_calls.size
    assert_equal 1, after_calls.size
    message, actor, group, mount = recipient_calls.first
    assert_equal "Controller hooks.", message.recordable.body
    assert_equal @staff, actor
    assert_equal @group, group
    assert_equal @mount, mount
    after_message, after_actor, after_group = after_calls.first
    assert_equal message, after_message
    assert_equal @staff, after_actor
    assert_equal @group, after_group
    assert_notified @customer
    refute_notified @extra
  end

  test "nil from the resolver keeps the default fan-out" do
    configure_hooks!(recipients: ->(message:, actor:, group:, mount:) { nil })

    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Default set.",
      actor: @staff
    )
    perform_notify_jobs

    assert_notified @customer
    assert_notified @extra
    refute_notified @staff
  end

  test "an empty resolver list notifies nobody and does not enqueue fan-out" do
    configure_hooks!(recipients: ->(message:, actor:, group:, mount:) { [] })

    assert_no_enqueued_jobs(only: RecordingStudioMessages::NotifyGrantedActorsJob) do
      RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Quiet.",
        actor: @staff
      )
    end

    refute_notified @customer
    refute_notified @extra
    refute_notified @staff
  end

  test "an explicit recipients argument wins over the resolver" do
    configure_hooks!(recipients: ->(message:, actor:, group:, mount:) { [@extra] })

    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Override.",
      actor: @staff,
      recipients: [@customer]
    )
    perform_notify_jobs

    assert_notified @customer
    refute_notified @extra
  end

  test "after_send receives message actor group inside the send transaction" do
    seen = nil
    in_transaction = nil
    visible_in_txn = nil

    configure_hooks!(
      after_send: lambda { |message:, actor:, group:|
        seen = [message, actor, group]
        in_transaction = RecordingStudioMessages::Message.connection.transaction_open?
        visible_in_txn = RecordingStudio::Recording.exists?(message.id)
        raise Boom, "roll it back"
      }
    )

    before = RecordingStudioMessages.message_recordings(@group).count
    error = assert_raises(Boom) do
      RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Hooked.",
        actor: @staff
      )
    end

    assert_equal "roll it back", error.message
    assert seen
    message, actor, group = seen
    assert_equal "Hooked.", message.recordable.body
    assert_equal @staff, actor
    assert_equal @group, group
    assert in_transaction
    assert visible_in_txn
    assert_equal before, RecordingStudioMessages.message_recordings(@group).count
    assert_no_enqueued_jobs(only: RecordingStudioMessages::NotifyGrantedActorsJob)
  end

  test "a non-callable recipients hook raises ArgumentError" do
    configure_hooks!(recipients: "everyone")

    error = assert_raises(ArgumentError) do
      RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Nope.",
        actor: @staff
      )
    end

    assert_equal "recipients must be callable", error.message
  end

  test "a non-callable after_send hook raises ArgumentError" do
    configure_hooks!(after_send: "later")

    error = assert_raises(ArgumentError) do
      RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Nope.",
        actor: @staff
      )
    end

    assert_equal "after_send must be callable", error.message
  end

  test "notify false does not resolve recipients" do
    configure_hooks!(recipients: "everyone")

    message = RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Quiet write.",
      actor: @staff,
      notify: false
    )

    assert_equal "Quiet write.", message.recordable.body
  end

  test "with no hooks send_message still notifies every other granted actor" do
    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Unchanged.",
      actor: @staff
    )
    perform_notify_jobs

    assert_notified @customer
    assert_notified @extra
    refute_notified @staff
  end

  private

  class Boom < StandardError; end

  def configure_hooks!(recipients: nil, after_send: nil)
    options = {
      keys: [:support],
      contacts: DummyCatalog::CONTACTS
    }
    options[:recipients] = recipients if recipients
    options[:after_send] = after_send if after_send
    RecordingStudio.set_capability_options(:messages, on: Workspace, **options)
  end

  def restore_workspace_messages_options!
    if @original_options
      RecordingStudio.set_capability_options(:messages, on: Workspace, **@original_options)
    else
      RecordingStudio.set_capability_options(
        :messages,
        on: Workspace,
        keys: [:support],
        contacts: DummyCatalog::CONTACTS
      )
    end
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
