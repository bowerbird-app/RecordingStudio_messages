# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    NOTICE_PREVIEW_LENGTH = 120
    private_constant :NOTICE_PREVIEW_LENGTH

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

      def self.workspace(recipients:, root_recording:, notification_type: nil, **notice)
        return if recipients.empty? || root_recording.blank?

        NoticeTitles.each(recipients, notice) do |batch, titled|
          notify(workspace_fields(titled, batch, root_recording, notification_type))
        end
      end

      def self.personal(recipients:, notification_type: nil, **notice)
        return if recipients.empty?

        NoticeTitles.each(recipients, notice) do |batch, titled|
          notify(personal_fields(titled, batch, notification_type))
        end
      end

      def self.same?(left, right)
        left.instance_of?(right.class) && left.id.to_s == right.id.to_s
      end

      def self.workspace_fields(notice, recipients, root_recording, notification_type)
        notice.merge(
          params: params_for(notice, truncated_preview(notice[:body], notice[:actor])),
          recipients: recipients,
          type: notification_type || RecordingStudioMessages::MESSAGE_RECEIVED_TYPE,
          root_recording: root_recording,
          recording: true
        )
      end
      private_class_method :workspace_fields

      def self.personal_fields(notice, recipients, notification_type)
        notice.merge(
          params: params_for(notice, truncated_preview(notice[:body], notice[:actor])),
          recipients: recipients,
          type: notification_type || RecordingStudioMessages::MESSAGE_RECEIVED_PERSONAL_TYPE,
          url: RecordingStudioMessages::Engine.routes.url_helpers.my_message_path(notice[:group_recording]),
          recording: notification_type.nil? ||
            RecordingStudioNotifications.notification_types[notification_type]&.scope == :global
        )
      end
      private_class_method :personal_fields

      def self.params_for(notice, preview)
        { conversation: NoticeTitles.name(notice), body: preview }
      end
      private_class_method :params_for

      def self.notify(notice)
        RecordingStudioNotifications.notify_each(**deliverable(notice))
      end
      private_class_method :notify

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
          params: notice[:params],
          url: notice[:url],
          metadata: metadata(notice[:group_recording], notice[:message_recording])
        }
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

      def self.truncated_preview(body, actor)
        ActorName.notice_line(body, actor).truncate(NOTICE_PREVIEW_LENGTH)
      end
      private_class_method :truncated_preview
    end

    module NoticeTitles
      module_function

      def name(notice)
        return notice[:conversation_title].to_s if notice.key?(:conversation_title)

        GroupTitle.for(notice[:group_recording], viewer: nil).to_s
      end

      def each(recipients, notice)
        grouped = recipients.group_by { |person| GroupTitle.for(notice[:group_recording], viewer: person) }
        grouped.each do |title, batch|
          yield batch, notice.merge(conversation_title: title)
        end
      end
    end
  end
end
