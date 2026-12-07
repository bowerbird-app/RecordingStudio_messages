# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class NotifyRecipientList
      def self.call(...)
        new(...).call
      end

      def initialize(group_recording:, actor:, recipients:)
        @group_recording = group_recording
        @actor = actor
        @recipients = recipients
      end

      def call
        list = drop_sender(candidates)
        return list if @recipients.nil?

        list.select { |recipient| can_view?(recipient) }
      end

      private

      def candidates
        return Array.wrap(@recipients).compact unless @recipients.nil?
        return viewers if inherited_group?

        RecordingStudioMessages.granted_actors(@group_recording)
      end

      def drop_sender(list)
        list.reject { |recipient| MessageNotice.same?(recipient, @actor) }
      end

      def can_view?(recipient)
        return false unless defined?(RecordingStudioAccessible)
        return false if recipient.blank? || @group_recording.blank?

        RecordingStudioAccessible.authorized?(
          actor: recipient,
          recording: @group_recording,
          role: :view
        )
      end

      def inherited_group?
        MountAccess.inherited?(@group_recording&.parent_recording)
      end

      def viewers
        return [] unless defined?(RecordingStudioAccessible)
        return [] if @group_recording.blank?

        RecordingStudioAccessible.actors_with_access(
          recording: @group_recording,
          minimum_role: :view
        ).filter_map(&:actor).uniq
      end
    end
  end
end
