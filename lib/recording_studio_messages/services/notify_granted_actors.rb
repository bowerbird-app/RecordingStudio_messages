# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class NotifyGrantedActors
      def self.call(...)
        new(...).call
      end

      def initialize(group_recording:, message_recording:, actor:, body:, url:, recipients: nil,
                     notification_type: nil)
        @group_recording = group_recording
        @message_recording = message_recording
        @actor = actor
        @body = body
        @url = url
        @recipients = recipients
        @notification_type = notification_type
      end

      def call
        recipients = other_granted_actors
        return if recipients.empty?

        members, others = MessageNotice.partition(recipients, root: ticket_root)
        return file_workspace(recipients) unless RecordingStudioMessages.personal_notices_supported?

        file_workspace(members) if members.any?
        file_personal(others) if others.any?
      end

      private

      def other_granted_actors
        NotifyRecipientList.call(
          group_recording: @group_recording,
          actor: @actor,
          recipients: @recipients
        )
      end

      def file_workspace(recipients)
        MessageNotice.workspace(
          **notice_context,
          url: @url,
          recipients: recipients,
          root_recording: ticket_root,
          notification_type: workspace_notification_type
        )
      end

      def file_personal(recipients)
        MessageNotice.personal(
          **notice_context,
          recipients: recipients,
          notification_type: @notification_type
        )
      end

      def notice_context
        {
          group_recording: @group_recording,
          message_recording: @message_recording,
          actor: @actor,
          body: @body
        }
      end

      def workspace_notification_type
        RecordingStudioMessages.workspace_notification_type(
          @group_recording,
          explicit: @notification_type
        )
      end

      def ticket_root
        @ticket_root ||= @group_recording.root_recording || @group_recording
      end
    end
  end
end
