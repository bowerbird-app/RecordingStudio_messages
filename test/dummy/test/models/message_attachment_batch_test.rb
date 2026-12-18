# frozen_string_literal: true

require "test_helper"

class MessageAttachmentBatchTest < ActiveSupport::TestCase
  include RecordingStudioMessages::PanelHelper

  setup do
    @staff = User.create!(
      email: "files-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Ada Staff"
    )
    @workspace = Workspace.create!(name: "Files #{SecureRandom.hex(4)}")
    @root = RecordingStudio.create_root_recording!(@workspace, actor: @staff)
    RecordingStudioAccessible.bootstrap_owner_access!(recording: @root, actor: @staff)
    @mount = @root.ensure_message_mount("support", actor: @staff)
    @group = RecordingStudioMessages.create_group(@mount, title: "Files", actor: @staff)
    Current.actor = @staff
  end

  test "attachment queries stay constant as the thread grows" do
    small = send_thread(2)
    small_queries = attachment_queries { message_attachments_by_parent(small) }
    large = send_thread(4)
    large_queries = attachment_queries { message_attachments_by_parent(small + large) }

    assert_equal 2, small.size
    assert_equal 6, (small + large).size
    assert_equal small_queries.size, large_queries.size
    assert_operator small_queries.size, :<=, 4
    assert small_queries.any? { |sql| sql.include?("recording_studio_attachable_attachments") }
    assert small_queries.any? { |sql| sql.include?("active_storage_blobs") }
  end

  test "the batch map groups kept attachments and skips a trashed file" do
    first = send_line("one.txt")
    second = send_line("two.txt")
    trashed = first.attachments.first
    trashed.update_columns(trashed_at: Time.current)

    grouped = message_attachments_by_parent([first, second])

    assert_equal [], grouped.fetch(first.id, [])
    assert_equal [ "two.txt" ], grouped.fetch(second.id).map { |row| row.recordable.original_filename }
    assert grouped[second.id].first.recordable.association(:file_attachment).loaded?
  end

  test "a single message render falls back to message_attachments_for" do
    message = send_line("note.txt", body: "Here are the notes")
    helper = ApplicationController.new.view_context
    helper.extend(RecordingStudioMessages::PanelHelper)
    locals = {
      message_recording: message,
      current_actor: @staff,
      last_message: true,
      readers: [],
      visible_references: []
    }

    rendered = helper.render(partial: "recording_studio_messages/message_groups/message", locals: locals)
    hidden = helper.render(
      partial: "recording_studio_messages/message_groups/message",
      locals: locals.merge(attachments: [])
    )

    assert_includes rendered, "note.txt"
    refute_includes hidden, "note.txt"
    assert_equal [ message.attachments.first.id ], message_attachments_for(message).map(&:id)
  end

  test "the message list passes the preloaded map into each line" do
    send_line("listed.txt", body: "Here is the list")
    helper = ApplicationController.new.view_context
    helper.extend(RecordingStudioMessages::PanelHelper)
    recordings = RecordingStudioMessages.message_recordings(@group).to_a

    queries = attachment_queries do
      @html = helper.render(
        partial: "recording_studio_messages/message_groups/message_list",
        locals: {
          group_recording: @group,
          message_recordings: recordings,
          current_actor: @staff
        }
      )
    end

    assert_includes @html, "listed.txt"
    assert_equal 1, queries.count { |sql| sql.include?("recording_studio_attachable_attachments") }
  end

  private

  def send_thread(count)
    count.times.map { |index| send_line("file-#{index}-#{SecureRandom.hex(2)}.txt") }
  end

  def send_line(filename, body: "See the file")
    RecordingStudioMessages.send_message(
      group_recording: @group,
      body: body,
      actor: @staff,
      files: [ {
        io: StringIO.new("notes"),
        filename: filename,
        content_type: "text/plain",
        name: filename
      } ],
      notify: false
    )
  end

  def attachment_queries
    queries = []
    callback = lambda do |*_args, payload|
      sql = payload[:sql].to_s
      name = payload[:name].to_s
      next if name.include?("SCHEMA") || name == "CACHE"
      next if sql.match?(/\A(?:BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)\b/i)
      next unless sql.include?("recording_studio_attachable_attachments") || sql.include?("active_storage_") ||
                  (sql.include?("recording_studio_recordings") && sql.include?("parent_recording_id"))

      queries << sql
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    queries
  end
end
