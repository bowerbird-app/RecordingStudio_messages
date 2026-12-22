# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class CreateGroup
      def self.call(...)
        new(...).call
      end

      def initialize(mount_recording, actor:, title: nil, tags: nil, admin: nil, recipients: nil, body: nil,
                     notification_type: nil)
        @mount_recording = mount_recording
        @title = title.to_s.strip
        @actor = actor
        @tags = tags
        @admin = admin
        @recipients = recipients.nil? ? nil : Array.wrap(recipients)
        @body = body.to_s
        @notification_type = notification_type
      end

      def call
        validate!
        persist!
      end

      private

      def persist!
        checked = MessageGroupTags.normalize_tags(@tags)
        members = resolved_members
        RecordingStudio::Recording.transaction { write!(checked, members) }
      end

      def write!(checked, members)
        group_recording = record_group
        CreateGroupPeople.new(
          mount: @mount_recording, actor: @actor, admin: @admin, members: members
        ).grant!(group_recording)
        checked.each { |key, recording| MessageGroupTags.tag(group_recording, key: key, recording: recording) }
        send_first_message!(group_recording) if members || (@recipients.nil? && @body.strip.present?)
        group_recording
      end

      def record_group
        group = RecordingStudioMessages::MessageGroup.new(title: @title.presence)
        RecordingStudioMessages.trusted_write(action: :create_group, mount_recording: @mount_recording) do
          RecordingStudio.record!(
            action: "created",
            recordable: group,
            root_recording: @mount_recording.root_recording || @mount_recording,
            parent_recording: @mount_recording,
            actor: @actor
          ).recording
        end
      end

      def validate!
        raise ArgumentError, "mount recording is required" if @mount_recording.blank?
        raise ArgumentError, "actor is required" if @actor.blank?
        raise RecordingStudioMessages::Error, Copy.t("errors.title_too_long") if @title.length > MessageGroup::TITLE_MAX

        @notification_type = RecordingStudioMessages.checked_notification_type(@notification_type)

        validate_start! if @recipients
        raise RecordingStudioMessages::Error, "Groups must be created under a message mount" unless mount_recordable?

        RecordingStudioMessages.check_center_notification_type!(@mount_recording, explicit: @notification_type)
      end

      def validate_start!
        raise RecordingStudioMessages::Error, Copy.t("errors.write_message") if @body.strip.blank?
      end

      def resolved_members
        return if @recipients.nil?

        Contacts.resolve!(mount: @mount_recording, actor: @actor, recipients: @recipients)
      end

      def mount_recordable?
        @mount_recording.recordable_type == "RecordingStudioMessages::MessageMount"
      end

      def send_first_message!(group_recording)
        RecordingStudioMessages.send_message(
          group_recording: group_recording,
          body: @body,
          actor: @actor,
          files: [],
          notify: true,
          url: RecordingStudioMessages::Engine.routes.url_helpers.message_group_path(group_recording),
          notification_type: @notification_type
        )
      end
    end
  end
end
