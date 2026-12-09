# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class SendFromPanelTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
  end

  test "staff can send a follow-up from the message center panel" do
    sign_in @staff
    group = DummyCatalog.support_group_recording

    assert_difference -> { RecordingStudioMessages.message_recordings(group).count }, +1 do
      post recording_studio_messages.message_group_messages_path(group), params: {
        message: { body: "Trying a quieter type scale next." },
        return_to: "/staff/message_center?group_id=#{group.id}"
      }
    end

    assert_redirected_to "/staff/message_center?group_id=#{group.id}"
    follow_redirect!
    assert_includes response.body, "Trying a quieter type scale next."
    assert_includes response.body, "Sent."
  end

  test "staff send replaces the message center thread over turbo without a full visit" do
    sign_in @staff
    group = DummyCatalog.support_group_recording
    body = "The charcoal bubble should land in place."

    assert_difference -> { RecordingStudioMessages.message_recordings(group).count }, +1 do
      post recording_studio_messages.message_group_messages_path(group),
           params: {
             message: { body: body },
             return_to: staff_message_center_path
           },
           as: :turbo_stream
    end

    assert_response :success
    assert_equal Mime[:turbo_stream], response.media_type
    assert_includes response.body, %(turbo-stream action="replace" target="conversation-#{group.id}-messages")
    assert_includes response.body, %(turbo-stream action="replace" target="conversation-#{group.id}-composer")
    assert_includes response.body, body
    refute_includes response.body, "Sent."
  end

  test "a chat bubble shows an apostrophe once" do
    sign_in @staff
    group = DummyCatalog.support_group_recording

    post recording_studio_messages.message_group_messages_path(group),
         params: {
           message: { body: "It's quieter." },
           return_to: staff_message_center_path
         },
         as: :turbo_stream

    assert_response :success
    assert_includes response.body, "It&#39;s quieter."
    refute_includes response.body, "&amp;#39;"
    refute_includes response.body, "It&amp;#39;s quieter."
  end

  test "a blank turbo stream send leaves the draft and shows the error" do
    sign_in @staff
    group = DummyCatalog.support_group_recording

    assert_no_difference -> { RecordingStudioMessages.message_recordings(group).count } do
      post recording_studio_messages.message_group_messages_path(group),
           params: { message: { body: "   " }, return_to: staff_message_center_path },
           as: :turbo_stream
    end

    assert_response :unprocessable_entity
    assert_equal Mime[:turbo_stream], response.media_type
    assert_includes response.body, RecordingStudioMessages::Copy.t("errors.write_or_attach")
    assert_includes response.body, %(turbo-stream action="update" target="conversation-#{group.id}-composer-error")
    refute_includes response.body, %(turbo-stream action="replace" target="conversation-#{group.id}-composer")
  end

  test "a blank html send still redirects with the alert" do
    sign_in @staff
    group = DummyCatalog.support_group_recording

    return_to = "/staff/message_center"
    assert_no_difference -> { RecordingStudioMessages.message_recordings(group).count } do
      post recording_studio_messages.message_group_messages_path(group),
           params: { message: { body: "   " }, return_to: return_to }
    end

    assert_redirected_to return_to
    assert_equal RecordingStudioMessages::Copy.t("errors.write_or_attach"), flash[:alert]
  end

  test "return_to with a second slash or a backslash stays on the conversation" do
    sign_in @staff
    group = DummyCatalog.support_group_recording
    conversation = recording_studio_messages.message_group_path(group)

    [ "/\\evil.example", "//evil.example" ].each do |return_to|
      post recording_studio_messages.message_group_messages_path(group), params: {
        message: { body: "Stay on the message center." },
        return_to: return_to
      }

      assert_redirected_to conversation
      refute_includes response.location.to_s, "evil.example"
    end
  end
end
