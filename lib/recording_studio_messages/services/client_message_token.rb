# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class ClientMessageToken
      def initialize(group_recording:, client_token:)
        @group_recording = group_recording
        @client_token = client_token.to_s.strip.presence
      end

      def recording
        return if @client_token.blank?

        message = RecordingStudioMessages::Message.find_by(client_token: @client_token)
        return if message.blank?

        recording = RecordingStudio::Recording.unscoped.find_by(
          recordable_type: RecordingStudioMessages::MESSAGE_TYPE,
          recordable_id: message.id
        )
        return if recording.blank? || recording.parent_recording_id != @group_recording.id

        recording
      end
    end
  end
end
