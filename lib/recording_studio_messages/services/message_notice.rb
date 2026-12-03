# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    NOTICE_BODY_KEY = "#{Copy::PREFIX}.notices.body".freeze
    NOTICE_PREVIEW_LENGTH = 120
    NOTICE_TITLE_KEYS = {
      personal: "#{Copy::PREFIX}.notices.personal_title",
      personal_named: "#{Copy::PREFIX}.notices.personal_title_named",
      workspace: "#{Copy::PREFIX}.notices.workspace_title",
      workspace_named: "#{Copy::PREFIX}.notices.workspace_title_named"
    }.freeze
    private_constant :NOTICE_BODY_KEY, :NOTICE_PREVIEW_LENGTH, :NOTICE_TITLE_KEYS

    class MessageNotice
      def self.partition(recipients, root:)
        return [[], []] if recipients.empty?
        return [[], recipients] unless defined?(RecordingStudioAccessible)

        viewers = RecordingStudioAccessible.actors_with_access(
          recording: root,
          minimum_role: :view
        ).filter_map(&:actor)
        recipients.partition { |recipient| viewers.any? { |viewer| same?(viewer, recipient) } }
      end

      def self.workspace(recipients:, root_recording:, ticket_root:, **notice)
        return if recipients.empty? || root_recording.blank?

        on_ticket = same_root?(root_recording, ticket_root)
        fields = workspace_fields(notice, recipients, root_recording, on_ticket)
        RecordingStudioNotifications.notify_each(**deliverable(fields))
      end

      def self.personal(recipients:, **notice)
        return if recipients.empty?

        RecordingStudioNotifications.notify_each(**deliverable(personal_fields(notice, recipients)))
      end

      def self.same?(left, right)
        left.instance_of?(right.class) && left.id.to_s == right.id.to_s
      end

      def self.workspace_fields(notice, recipients, root_recording, on_ticket)
        preview = on_ticket ? truncated_preview(notice[:body]) : nil
        notice.merge(
          copy_for(notice, :workspace, preview),
          recipients: recipients,
          type: :message_received,
          root_recording: root_recording,
          recording: on_ticket
        )
      end
      private_class_method :workspace_fields

      def self.personal_fields(notice, recipients)
        notice.merge(
          copy_for(notice, :personal, truncated_preview(notice[:body])),
          recipients: recipients,
          type: RecordingStudioMessages::MESSAGE_RECEIVED_PERSONAL_TYPE,
          url: conversation_url(notice[:group_recording]),
          recording: true
        )
      end
      private_class_method :personal_fields

      def self.deliverable(notice)
        attributes = core(notice)
        attributes[:root_recording] = notice[:root_recording] if notice[:root_recording]
        attach_conversation!(attributes, notice)
        attributes[:thread_key] = notice[:group_recording].id.to_s if RecordingStudioMessages.thread_key_supported?
        attributes
      end
      private_class_method :deliverable

      def self.core(notice)
        {
          recipients: notice[:recipients],
          notification_type: notice[:type],
          actor: notice[:actor],
          title_key: notice[:title_key],
          body_key: notice[:body_key],
          params: notice[:params] || {},
          url: notice[:url],
          metadata: metadata(notice[:group_recording], notice[:message_recording])
        }.compact
      end
      private_class_method :core

      def self.attach_conversation!(attributes, notice)
        return unless notice[:recording]
        return unless RecordingStudioMessages.recording_supported?

        attributes[:recording] = notice[:group_recording]
      end
      private_class_method :attach_conversation!

      def self.metadata(group_recording, message_recording)
        { message_group_id: group_recording.id, message_id: message_recording.id }
      end
      private_class_method :metadata

      def self.same_root?(left, right)
        left.present? && right.present? && left.instance_of?(right.class) && left.id.to_s == right.id.to_s
      end
      private_class_method :same_root?

      def self.copy_for(notice, scope, preview)
        title = conversation_title(notice[:group_recording])
        {
          title_key: NOTICE_TITLE_KEYS.fetch(title ? :"#{scope}_named" : scope),
          body_key: (NOTICE_BODY_KEY unless preview.nil?),
          params: { conversation: title, body: preview }.compact
        }
      end
      private_class_method :copy_for

      def self.truncated_preview(body)
        body.to_s.truncate(NOTICE_PREVIEW_LENGTH)
      end
      private_class_method :truncated_preview

      def self.conversation_title(group_recording)
        group_recording.recordable&.title.to_s.strip.presence
      end
      private_class_method :conversation_title

      def self.conversation_url(group_recording)
        RecordingStudioMessages::Engine.routes.url_helpers.my_message_path(group_recording)
      end
      private_class_method :conversation_url
    end
  end
end
