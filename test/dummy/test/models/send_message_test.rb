# frozen_string_literal: true

require "test_helper"

class SendMessageTest < ActiveSupport::TestCase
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
    @workspace = Workspace.create!(name: "Send #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(@workspace, actor: @staff)
    RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @staff)
    @mount = @root.ensure_message_mount("support", actor: @staff)
    @group = RecordingStudioMessages.create_group(@mount, title: "Notify conversation", actor: @staff)
    result = RecordingStudioAccessible.grant_access(
      recording: @group,
      actor: @customer,
      role: :edit,
      manager_actor: @staff
    )
    raise result.error if result.failure?
  end

  test "send_message records a message, attaches a file, and notifies other granted actors" do
    Current.actor = @staff

    message_recording = RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Here is the quieter crop.",
      actor: @staff,
      files: [{
        io: StringIO.new("not a real image"),
        filename: "note.txt",
        content_type: "text/plain",
        name: "Note"
      }],
      url: "/staff/message_center"
    )
    perform_notify_jobs

    assert_equal "Here is the quieter crop.", message_recording.recordable.body
    assert_equal @group, message_recording.parent_recording
    assert message_recording.has_attachments?

    notifications = RecordingStudioNotifications::Notification.where(
      notification_type: "message_received_personal"
    )
    assert_equal 1, notifications.count
    assert_equal @customer, notifications.first.recipient
    assert_equal @staff, notifications.first.actor
    assert_nil notifications.first.root_recording_id
    assert_equal RecordingStudioMessages::Engine.routes.url_helpers.my_message_path(@group),
                 notifications.first.url
    refute_equal "/staff/message_center", notifications.first.url
  end

  test "send_message refuses actors without an accessible grant" do
    stranger = User.create!(
      email: "no-access-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!"
    )

    assert_raises(RecordingStudioMessages::NotAuthorized) do
      RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Should not land",
        actor: stranger
      )
    end
  end

  test "ensure_message_mount rejects a key that is not enabled on the type" do
    error = assert_raises(RecordingStudioMessages::Error) do
      @root.ensure_message_mount("inbox", actor: @staff)
    end

    assert_match(/inbox/, error.message)
  end

  test "a repeated client token returns the same message without after_send or notify" do
    token = SecureRandom.uuid
    calls = 0
    saved = nil

    with_after_send(->(*) { calls += 1 }) do
      assert_enqueued_jobs 1, only: RecordingStudioMessages::NotifyGrantedActorsJob do
        saved = RecordingStudioMessages.send_message(
          group_recording: @group,
          body: "Once #{token}",
          actor: @staff,
          client_token: token
        )
      end

      assert_equal 1, calls
      assert_equal token, saved.recordable.client_token

      assert_no_enqueued_jobs only: RecordingStudioMessages::NotifyGrantedActorsJob do
        again = RecordingStudioMessages.send_message(
          group_recording: @group,
          body: "Twice #{token}",
          actor: @staff,
          client_token: token
        )
        assert_equal saved, again
      end
    end

    assert_equal 1, calls
    assert_equal "Once #{token}", RecordingStudioMessages::Message.find_by!(client_token: token).body
    assert_equal 1, RecordingStudioMessages::Message.where(client_token: token).count
  end

  test "a client token unique race returns the message the other write saved" do
    token = SecureRandom.uuid
    calls = 0
    saved = nil

    with_after_send(->(*) { calls += 1 }) do
      saved = RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Winner #{token}",
        actor: @staff,
        client_token: token,
        notify: false
      )
      assert_equal 1, calls

      lookup = RecordingStudioMessages::Message.method(:find_by)
      hits = 0
      RecordingStudioMessages::Message.stub(:find_by, lambda { |*args, **kwargs|
        hits += 1
        next nil if hits == 1

        lookup.call(*args, **kwargs)
      }) do
        assert_no_enqueued_jobs only: RecordingStudioMessages::NotifyGrantedActorsJob do
          again = RecordingStudioMessages.send_message(
            group_recording: @group,
            body: "Loser #{token}",
            actor: @staff,
            client_token: token
          )
          assert_equal saved.id, again.id
        end
      end

      assert_operator hits, :>=, 2
    end

    assert_equal 1, calls
    assert_equal "Winner #{token}", RecordingStudioMessages::Message.find_by!(client_token: token).body
  end

  test "membership is accessible grants and does not add participant recordables" do
    actors = RecordingStudioMessages.granted_actors(@group).map(&:email)

    assert_includes actors, @staff.email
    assert_includes actors, @customer.email
    refute File.exist?(Rails.root.join("../../app/models/recording_studio_messages/participant.rb"))
  end

  private

  def with_after_send(hook)
    original = RecordingStudio.capability_options(:messages, for: Workspace)
    options = original ? original.dup : { keys: [:support] }
    options[:after_send] = hook
    RecordingStudio.set_capability_options(:messages, on: Workspace, **options)
    yield
  ensure
    RecordingStudio.set_capability_options(:messages, on: Workspace, **original) if original
  end
end
