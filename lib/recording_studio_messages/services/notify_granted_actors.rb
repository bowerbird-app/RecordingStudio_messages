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
        staff, rest = divide_staff(others)
        return file_by_root(members, staff, rest) unless RecordingStudioMessages.personal_notices_supported?

        file_workspace(members, ticket_root) if members.any?
        file_workspace(staff, admin_root) if staff.any?
        file_personal(rest) if rest.any?
      end

      private

      def other_granted_actors
        NotifyRecipientList.call(
          group_recording: @group_recording,
          actor: @actor,
          recipients: @recipients
        )
      end

      def file_by_root(members, staff, rest)
        on_ticket = members + rest
        file_workspace(on_ticket, ticket_root) if on_ticket.any?
        file_workspace(staff, admin_root) if staff.any?
      end

      def divide_staff(recipients)
        return [[], recipients] if admin_root.blank?

        recipients.partition { |recipient| staff_recipient?(recipient, admin_root) }
      end

      def file_workspace(recipients, root_recording)
        MessageNotice.workspace(
          **notice_context,
          url: @url,
          recipients: recipients,
          root_recording: root_recording,
          ticket_root: ticket_root,
          notification_type: @notification_type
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

      def ticket_root
        @ticket_root ||= @group_recording.root_recording || @group_recording
      end

      def admin_root
        return @admin_root if defined?(@admin_root)

        @admin_root = RecordingStudioMessages.configuration.resolved_admin_notification_root
      end

      def staff_recipient?(recipient, root)
        return false unless defined?(RecordingStudioAccessible)
        return false if recipient.blank?

        RecordingStudioAccessible.authorized?(
          actor: recipient,
          recording: root,
          role: :view
        )
      end
    end
  end
end
