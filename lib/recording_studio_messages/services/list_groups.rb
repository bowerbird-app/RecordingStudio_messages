# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class ListGroups
      def self.call(...)
        new(...).call
      end

      def initialize(actor:, mount_recording: nil, tags: nil, unread: false, after: nil, limit: nil)
        @actor = actor
        @mount_recording = mount_recording
        @tags = tags
        @unread = unread
        @after = after
        @limit = limit
      end

      def call
        return [] if @actor.blank?
        return [] if @mount_recording.blank?

        recordings = sort_recordings(loaded_recordings)
        recordings = page_after(recordings)
        recordings = recordings.first(@limit) if @limit.present?
        recordings
      end

      private

      def loaded_recordings
        scope = MessageGroupTags.restrict(accessible_group_recordings, @tags)
        scope = apply_unread(scope)
        scope.includes(:recordable).to_a
      end

      def apply_unread(scope)
        return scope unless @unread

        filtered = scope.except(:includes, :preload, :eager_load).unscope(:order)
        unread = MessageReads.unread_relation(filtered.joins(group_join), actor: @actor)
        scope.where(id: unread.reselect("recording_studio_recordings.id"))
      end

      def group_join
        quoted = RecordingStudio::Recording.connection.quote(RecordingStudioMessages::MESSAGE_GROUP_TYPE)
        <<~SQL.squish
          INNER JOIN recording_studio_message_groups
            ON recording_studio_message_groups.id = recording_studio_recordings.recordable_id
            AND recording_studio_recordings.recordable_type = #{quoted}
        SQL
      end

      def accessible_group_recordings
        RecordingStudioAccessible.recordings_for(
          actor: @actor,
          parent_recording: @mount_recording,
          minimum_role: :view,
          recordable_type: RecordingStudioMessages::MESSAGE_GROUP_TYPE
        )
      end

      def sort_recordings(recordings)
        recordings.sort_by { |group_recording| sort_key(group_recording) }
      end

      def page_after(recordings)
        return recordings if @after.blank?

        cursor = sort_key(@after)
        recordings.select { |group_recording| (sort_key(group_recording) <=> cursor) == 1 }
      end

      # Latest activity, then recording id. The visible name is computed per person,
      # so it is not a stable sort key and would make page cursors differ by viewer.
      def sort_key(group_recording)
        [-latest_activity_at(group_recording).to_i, group_recording.id.to_s]
      end

      def latest_activity_at(group_recording)
        group_recording.recordable&.last_message_at ||
          group_recording.created_at ||
          Time.zone.at(0)
      end
    end
  end
end
