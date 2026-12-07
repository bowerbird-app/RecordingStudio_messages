# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class SendMessageNotify
      def initialize(group_recording:, actor:, url:, notify:, preview:, body:, notification_type:, recipients:)
        @group_recording = group_recording
        @actor = actor
        @url = url
        @notify = notify
        @preview = preview
        @body = body
        @notification_type = notification_type
        @recipients = recipients.nil? ? nil : Array.wrap(recipients)
      end

      def after_write!(message_recording)
        run_after_send!(message_recording)
        enqueue!(message_recording)
      end

      private

      def run_after_send!(message_recording)
        SendHooks.run_after_send(
          message: message_recording,
          actor: @actor,
          group: @group_recording,
          mount: @group_recording.parent_recording
        )
      end

      def enqueue!(message_recording)
        return unless @notify

        recipients = drop_sender(resolved_recipients(message_recording))
        return if recipients == []

        NotifyGrantedActorsJob.enqueue_after_commit(
          deferred_notice(message_recording).merge(recipients: recipients)
        )
      end

      def resolved_recipients(message_recording)
        return @recipients unless @recipients.nil?

        result = SendHooks.resolve_recipients(
          message: message_recording,
          actor: @actor,
          group: @group_recording,
          mount: @group_recording.parent_recording
        )
        return if result.nil?

        Array.wrap(result)
      end

      def drop_sender(recipients)
        return recipients if recipients.nil?

        Array.wrap(recipients).compact.reject { |recipient| MessageNotice.same?(recipient, @actor) }
      end

      def deferred_notice(message_recording)
        {
          group_recording: @group_recording,
          message_recording: message_recording,
          actor: @actor,
          body: @preview.presence || @body,
          url: @url,
          notification_type: @notification_type
        }
      end
    end
  end
end
