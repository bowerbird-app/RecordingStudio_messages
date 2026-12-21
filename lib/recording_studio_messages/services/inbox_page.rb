# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class InboxPage
      include InboxPageTitleLoads
      include InboxPageTitles

      ACCESS_TYPE = "RecordingStudio::Access"
      LATEST_MESSAGE_ORDER = "recording_studio_recordings.parent_recording_id, " \
                             "recording_studio_recordings.created_at DESC, " \
                             "recording_studio_recordings.id DESC"
      FIRST_MESSAGE_ORDER = "recording_studio_recordings.parent_recording_id, " \
                            "recording_studio_recordings.created_at ASC, " \
                            "recording_studio_recordings.id ASC"

      def initialize(group_recordings, actor: nil)
        @group_recordings = Array(group_recordings)
        @actor = actor
      end

      def latest_for(group_recording)
        latest_by_id[group_recording.id]
      end

      def actors_for(group_recording)
        actors_by_id[group_recording.id] || []
      end

      def ready?(group_recording)
        preview_for(group_recording).present?
      end

      def preview_for(group_recording)
        latest = latest_for(group_recording)
        return if latest.blank?

        MessageReferences.fallback_body(
          latest.recordable&.body,
          reference_slots[latest.id.to_s]
        ).presence
      end

      def unread?(group_recording)
        unread_ids.include?(group_recording.id)
      end

      private

      def unread_ids
        @unread_ids ||= load_unread_ids
      end

      def latest_by_id
        @latest_by_id ||= load_latest_by_id
      end

      def reference_slots
        @reference_slots ||= VisibleMessageReferences.call(latest_by_id.values, actor: @actor)
      end

      def actors_by_id
        @actors_by_id ||= load_actors_by_id
      end

      def group_ids
        @group_ids ||= @group_recordings.map(&:id)
      end

      def load_unread_ids
        return Set.new if @actor.blank? || group_ids.empty?

        Set.new(
          RecordingStudioMessages::Services::MessageReads.unread_ids_among(group_ids, actor: @actor)
        )
      end

      def load_latest_by_id
        return {} if group_ids.empty?

        latest_message_recordings.index_by(&:parent_recording_id)
      end

      def latest_message_recordings
        RecordingStudio::Recording.unscoped
                                  .kept
                                  .select(latest_message_select)
                                  .where(
                                    parent_recording_id: group_ids,
                                    recordable_type: RecordingStudioMessages::MESSAGE_TYPE
                                  )
                                  .includes(:recordable, :root_recording, events: :actor)
                                  .order(Arel.sql(LATEST_MESSAGE_ORDER))
      end

      def latest_message_select
        Arel.sql(
          "DISTINCT ON (recording_studio_recordings.parent_recording_id) recording_studio_recordings.*"
        )
      end

      def load_actors_by_id
        return {} if group_ids.empty?
        return {} unless defined?(RecordingStudioAccessible)

        recordings = kept_recordings
                     .where(parent_recording_id: group_ids, recordable_type: ACCESS_TYPE)
                     .includes(recordable: :actor)
        recordings.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |recording, map|
          actor = recording.recordable&.actor
          map[recording.parent_recording_id] << actor if actor
        end
      end

      def kept_recordings
        RecordingStudio::Recording.unscoped.kept
      end
    end
  end
end
