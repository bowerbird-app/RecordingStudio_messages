# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class InboxCard
      PREVIEW_LIMIT = 3
      MOUNT_PREVIEW_ORDER = "recording_studio_message_groups.last_message_at DESC, " \
                            "recording_studio_recordings.id DESC"

      def self.build(actor:, title:, mine: false, mount: nil, limit: PREVIEW_LIMIT)
        new(actor:, title:, mine:, mount:, limit:)
      end

      def initialize(actor:, title:, mine:, mount:, limit:)
        @actor = actor
        @title = title.to_s.strip
        @mine = mine == true
        @mount = mount
        @limit = Integer(limit)
        validate!
        @visible = any_conversations?
        @groups = @visible ? preview_groups : []
        @unread_count = @visible ? count_unread : 0
      end

      attr_reader :actor, :title, :mount, :groups, :unread_count, :limit

      def mine?
        @mine
      end

      def visible?
        @visible
      end

      def row_inbox
        return :my_messages if mine?

        nil
      end

      private

      def validate!
        raise ArgumentError, "pass a title" if @title.blank?
        raise ArgumentError, "limit must be at least 1" if @limit < 1
        return if @mine ^ @mount.present?

        raise ArgumentError, "pass mine: true or mount:"
      end

      def any_conversations?
        return false if @actor.blank?

        conversations_with_messages.except(:includes).exists?
      end

      def preview_groups
        scope = conversations_with_messages
        scope = scope.preload(:recordable) unless mine?
        scope.limit(@limit).to_a
      end

      def count_unread
        return RecordingStudioMessages.unread_count(actor: @actor) if mine?

        mount_unread_groups.count { |group| group.recordable&.last_message_at.present? }
      end

      def conversations_with_messages
        scope = mine? ? mine_scope : ordered_mount_scope
        scope.where("recording_studio_message_groups.last_message_at IS NOT NULL")
      end

      def ordered_mount_scope
        mount_scope.joins(message_group_join).order(Arel.sql(MOUNT_PREVIEW_ORDER))
      end

      def message_group_join
        quoted_type = RecordingStudio::Recording.connection.quote(RecordingStudioMessages::MESSAGE_GROUP_TYPE)
        <<~SQL.squish
          INNER JOIN recording_studio_message_groups
            ON recording_studio_message_groups.id = recording_studio_recordings.recordable_id
            AND recording_studio_recordings.recordable_type = #{quoted_type}
        SQL
      end

      def mount_unread_groups
        RecordingStudioMessages.viewable_group_recordings(
          actor: @actor,
          mount_recording: @mount,
          unread: true
        )
      end

      def mine_scope
        RecordingStudioMessages.my_group_recordings(actor: @actor)
      end

      def mount_scope
        return RecordingStudio::Recording.none if @mount.blank?
        return RecordingStudio::Recording.none unless defined?(RecordingStudioAccessible)

        RecordingStudioAccessible.recordings_for(
          actor: @actor,
          parent_recording: @mount,
          minimum_role: :view,
          recordable_type: RecordingStudioMessages::MESSAGE_GROUP_TYPE
        )
      end
    end
  end
end
