# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class SendFilesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  TINY_PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
  end

  test "a files-only image posts over turbo stream and renders in the bubble" do
    sign_in @staff
    group = DummyCatalog.support_group_recording
    upload = uploaded_png("dot.png")
    existing_ids = RecordingStudioMessages.message_recordings(group).except(:includes).pluck(:id)

    assert_difference -> { RecordingStudioMessages.message_recordings(group).count }, +1 do
      post recording_studio_messages.message_group_messages_path(group),
           params: { message: { body: "", files: [upload] } },
           headers: { "Accept" => Mime[:turbo_stream].to_s }
    end

    assert_response :success
    assert_equal Mime[:turbo_stream], response.media_type
    message = RecordingStudioMessages.message_recordings(group).where.not(id: existing_ids).sole
    attachment = message.attachments.first.recordable

    assert_predicate message, :has_attachments?
    assert_equal "", message.recordable.body.to_s
    assert_equal "image", attachment.attachment_kind.to_s
    assert_equal "dot.png", attachment.original_filename
    assert_select "img[alt=?]", attachment.name
  end

  private

  def uploaded_png(filename)
    @png = Tempfile.new(["dot", ".png"])
    @png.binmode
    @png.write(Base64.decode64(TINY_PNG))
    @png.rewind
    Rack::Test::UploadedFile.new(@png.path, "image/png", original_filename: filename)
  end
end
