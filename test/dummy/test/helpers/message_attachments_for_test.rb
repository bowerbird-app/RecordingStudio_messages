# frozen_string_literal: true

require "test_helper"

class MessageAttachmentsForTest < ActiveSupport::TestCase
  include RecordingStudioMessages::PanelHelper

  test "logs attachment lookup errors and returns an empty list" do
    recording = Object.new
    recording.define_singleton_method(:attachments) { raise RuntimeError, "blob missing" }

    io = StringIO.new
    previous = Rails.logger
    Rails.logger = Logger.new(io)

    assert_equal [], message_attachments_for(recording)
    assert_includes io.string, "[RecordingStudioMessages] message attachments failed"
    assert_includes io.string, "RuntimeError"
    assert_includes io.string, "blob missing"
  ensure
    Rails.logger = previous
  end
end
