# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class OptimisticSendTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    sign_in @staff
    @group = DummyCatalog.support_group_recording
  end

  test "a repeated client token creates one message" do
    token = SecureRandom.uuid
    2.times do |index|
      post recording_studio_messages.message_group_messages_path(@group),
           params: {
             message: { body: "Line #{index} #{token}", client_token: token },
             return_to: staff_message_center_path
           },
           as: :turbo_stream

      assert_response :success
    end

    saved = RecordingStudioMessages::Message.where(client_token: token)
    assert_equal 1, saved.count
    assert_equal "Line 0 #{token}", saved.first.body
    assert_includes response.body, %(target="pending-#{token}")
    assert_includes response.body, "Line 0 #{token}"
    refute_includes response.body, "Line 1 #{token}"
  end

  test "a token send replaces the pending bubble and not the message list" do
    RecordingStudio::Recording.where(id: RecordingStudioMessages.message_recordings(@group).map(&:id))
      .update_all(created_at: 3.days.ago)
    previous = RecordingStudioMessages.send_message(
      group_recording: @group,
      body: "Earlier line",
      actor: @staff,
      notify: false
    )
    previous.update_columns(created_at: 2.days.ago)
    token = SecureRandom.uuid
    body = "Landed in place #{token}"

    assert_difference -> { RecordingStudioMessages.message_recordings(@group).count }, +1 do
      post recording_studio_messages.message_group_messages_path(@group),
           params: {
             message: { body: body, client_token: token },
             return_to: staff_message_center_path
           },
           as: :turbo_stream
    end

    assert_response :success
    assert_equal Mime[:turbo_stream], response.media_type
    assert_includes response.body, %(turbo-stream action="replace" target="pending-#{token}")
    assert_includes response.body, %(turbo-stream action="replace" target="message-#{previous.id}")
    refute_includes response.body, %(turbo-stream action="replace" target="conversation-#{@group.id}-messages")
    refute_includes response.body, %(turbo-stream action="replace" target="conversation-#{@group.id}-composer")
    assert_includes response.body, body
    assert_includes response.body, "Sent "
    assert_includes response.body, I18n.l(Time.zone.today, format: "%-d %b %Y")
    previous_html = css_select(%(turbo-stream[target="message-#{previous.id}"])).map(&:inner_html).join
    landed_html = css_select(%(turbo-stream[target="pending-#{token}"])).map(&:inner_html).join
    assert_includes previous_html, "fp-chat-timestamp-reveal"
    refute_includes previous_html, "data-flat-pack-chat-group-status"
    refute_includes previous_html, "Sent "
    refute_includes landed_html, "fp-chat-timestamp-reveal"
    assert_includes landed_html, "data-flat-pack-chat-group-status"
    assert_includes landed_html, "Sent "
  end

  test "a 422 leaves the composer so the draft can be restored" do
    token = SecureRandom.uuid
    draft = "   "

    assert_no_difference -> { RecordingStudioMessages.message_recordings(@group).count } do
      post recording_studio_messages.message_group_messages_path(@group),
           params: {
             message: { body: draft, client_token: token },
             return_to: staff_message_center_path
           },
           as: :turbo_stream
    end

    assert_response :unprocessable_entity
    assert_equal Mime[:turbo_stream], response.media_type
    assert_includes response.body, RecordingStudioMessages::Copy.t("errors.write_or_attach")
    assert_includes response.body, %(turbo-stream action="update" target="conversation-#{@group.id}-composer-error")
    refute_includes response.body, %(turbo-stream action="replace" target="conversation-#{@group.id}-composer")
    refute_includes response.body, %(turbo-stream action="replace" target="conversation-#{@group.id}-messages")
    refute_includes response.body, %(target="pending-#{token}")
  end
end
