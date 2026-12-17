# frozen_string_literal: true

require "test_helper"

class NotifyGrantedActorsJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # origin/main inline notify after commit, measured in this dummy with the same
  # 2-member and 20-member setup. Slope is (queries_at_20 - queries_at_2) / 18.
  # 0.57.3 lists :push on message notice types, which adds one query per extra member.
  MAIN_SEND_NOTIFY_PER_MEMBER_SLOPE = 32.0

  setup do
    @staff = User.create!(
      email: "job-staff-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Job Staff"
    )
    @customer = User.create!(
      email: "job-customer-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Job Customer"
    )
    @workspace = Workspace.create!(name: "Job #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(@workspace, actor: @staff)
    RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @staff)
    @mount = @root.ensure_message_mount("support", actor: @staff)
    @group = RecordingStudioMessages.create_group(@mount, title: "Job thread", actor: @staff)
    grant!(@customer)
  end

  test "send_message enqueues the notify job and does not notify inline" do
    assert_enqueued_with(job: RecordingStudioMessages::NotifyGrantedActorsJob) do
      RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Queued.",
        actor: @staff,
        recipients: [@customer]
      )
    end

    assert_nil notice_for(@customer)
    perform_notify_jobs
    assert notice_for(@customer)
  end

  test "an empty recipients list does not enqueue the notify job" do
    assert_no_enqueued_jobs(only: RecordingStudioMessages::NotifyGrantedActorsJob) do
      RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Nobody.",
        actor: @staff,
        recipients: []
      )
    end

    assert_nil notice_for(@customer)
  end

  test "create_group opening line enqueues the notify job" do
    assert_enqueued_with(job: RecordingStudioMessages::NotifyGrantedActorsJob) do
      RecordingStudioMessages.create_group(
        @mount,
        title: "Opened with a line",
        actor: @staff,
        body: "First line."
      )
    end
  end

  test "the job drops an actor who lost view access before it ran" do
    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Too late.",
      actor: @staff,
      recipients: [@customer]
    )
    revoke!(@customer)

    perform_notify_jobs

    assert_nil notice_for(@customer)
  end

  test "an enqueue failure is logged and send_message still returns the line" do
    io = StringIO.new
    previous = Rails.logger
    Rails.logger = Logger.new(io)

    RecordingStudioMessages::NotifyGrantedActorsJob.stub(
      :perform_later,
      ->(*) { raise ActiveJob::EnqueueError, "queue down" }
    ) do
      message = RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Still saved.",
        actor: @staff,
        recipients: [@customer]
      )

      assert_equal "Still saved.", message.recordable.body
    end

    assert_includes io.string, "notify job enqueue failed"
    assert_includes io.string, "queue down"
    assert_nil notice_for(@customer)
  ensure
    Rails.logger = previous
  end

  test "send_message query count stays flat with 2 and with 20 granted actors" do
    small_group, small_staff = conversation_with_members(2)
    snapshot_send_queries(small_group, small_staff)
    small = snapshot_send_queries(small_group, small_staff)

    large_group, large_staff = conversation_with_members(20)
    snapshot_send_queries(large_group, large_staff)
    large = snapshot_send_queries(large_group, large_staff)

    assert_equal small, large
    assert_operator small, :>, 0
  end

  test "send_message plus notify job query slope does not grow versus main" do
    small_group, small_staff = conversation_with_members(2)
    snapshot_send_and_job_queries(small_group, small_staff)
    small = snapshot_send_and_job_queries(small_group, small_staff)

    large_group, large_staff = conversation_with_members(20)
    snapshot_send_and_job_queries(large_group, large_staff)
    large = snapshot_send_and_job_queries(large_group, large_staff)

    slope = (large - small) / 18.0
    assert_operator small, :>, 0
    assert_operator large, :>=, small
    assert_operator slope, :<=, MAIN_SEND_NOTIFY_PER_MEMBER_SLOPE
  end

  test "naming only the sender does not enqueue the notify job" do
    assert_no_enqueued_jobs(only: RecordingStudioMessages::NotifyGrantedActorsJob) do
      RecordingStudioMessages.send_message(
        group_recording: @group,
        body: "Just me.",
        actor: @staff,
        recipients: [@staff]
      )
    end
  end

  private

  def grant!(actor, group: @group, manager: @staff)
    result = RecordingStudioAccessible.grant_access(
      recording: group,
      actor: actor,
      role: :edit,
      manager_actor: manager
    )
    raise result.error if result.failure?
  end

  def revoke!(actor)
    access = RecordingStudioAccessible.access_recordings_for_actor(recording: @group, actor: actor).first
    result = RecordingStudioAccessible::Services::RevokeRecordingAccess.call(
      recording: @group,
      access_recording: access,
      manager_actor: @staff
    )
    raise result.error if result.failure?
  end

  def notice_for(actor)
    RecordingStudioNotifications::Notification.find_by(recipient: actor)
  end

  def conversation_with_members(count)
    staff = User.create!(
      email: "flat-staff-#{count}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Flat Staff #{count}"
    )
    workspace = Workspace.create!(name: "Flat #{count} #{SecureRandom.hex(4)}")
    root = RecordingStudio.create_root_recording!(workspace, actor: staff)
    RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: staff)
    mount = root.ensure_message_mount("support", actor: staff)
    group = RecordingStudioMessages.create_group(mount, title: "Flat #{count}", actor: staff)
    count.times do |index|
      person = User.create!(
        email: "flat-#{count}-#{index}-#{SecureRandom.hex(4)}@example.com",
        password: "Password123!",
        password_confirmation: "Password123!",
        name: "Flat #{count} #{index}"
      )
      grant!(person, group: group, manager: staff)
    end
    [group, staff]
  end

  def snapshot_send_queries(group, actor)
    ActiveRecord::Base.uncached { query_count { send_line(group, actor) } }
  end

  def snapshot_send_and_job_queries(group, actor)
    ActiveRecord::Base.uncached do
      query_count do
        send_line(group, actor)
        perform_notify_jobs
      end
    end
  end

  def send_line(group, actor)
    RecordingStudioMessages.send_message(
      group_recording: group,
      body: "Count me.",
      actor: actor
    )
  end

  def query_count
    count = 0
    callback = lambda do |*_args, payload|
      name = payload[:name].to_s
      next if name.include?("SCHEMA")
      next if name == "CACHE"
      next if payload[:cached]

      count += 1
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    count
  end
end
