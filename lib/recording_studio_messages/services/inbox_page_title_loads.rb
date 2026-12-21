# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    # Batch loads the people and parents an untitled inbox row needs.
    module InboxPageTitleLoads
      private

      def granted_people_by_id
        @granted_people_by_id ||= load_granted_people_by_id
      end

      def first_senders_by_id
        @first_senders_by_id ||= load_first_senders_by_id
      end

      def parents_by_id
        @parents_by_id ||= load_parents_by_id
      end

      def mount_owners_by_id
        @mount_owners_by_id ||= load_mount_owners_by_id
      end

      def load_actors_by_id
        granted_people_by_id
      end

      def load_granted_people_by_id
        return {} if group_ids.empty?
        return {} unless defined?(RecordingStudioAccessible)

        grant_recordings.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |recording, map|
          append_granted_actor(map, recording)
        end
      end

      def grant_recordings
        kept_recordings
          .where(parent_recording_id: group_ids, recordable_type: InboxPage::ACCESS_TYPE)
          .includes(recordable: :actor)
          .order(:created_at, :id)
      end

      def append_granted_actor(map, recording)
        actor = recording.recordable&.actor
        map[recording.parent_recording_id] << actor if actor
      end

      def load_first_senders_by_id
        return {} if group_ids.empty?

        first_message_recordings.to_h do |message|
          [message.parent_recording_id, sender_of(message)]
        end
      end

      def first_message_recordings
        RecordingStudio::Recording.unscoped
                                  .kept
                                  .select(first_message_select)
                                  .where(
                                    parent_recording_id: group_ids,
                                    recordable_type: RecordingStudioMessages::MESSAGE_TYPE
                                  )
                                  .includes(events: :actor)
                                  .order(Arel.sql(InboxPage::FIRST_MESSAGE_ORDER))
      end

      def first_message_select
        Arel.sql(
          "DISTINCT ON (recording_studio_recordings.parent_recording_id) recording_studio_recordings.*"
        )
      end

      def sender_of(message)
        actor_of(created_event(message))
      end

      def created_event(message)
        return if message.blank?

        created = event_list(message).select { |event| event.action == "created" }
        created.min_by { |event| [event.occurred_at || event.created_at, event.created_at] }
      end

      def event_list(message)
        association = message.association(:events)
        return association.target if association.loaded?

        association.scope.to_a
      end

      def actor_of(event)
        return if event.blank?
        return event.association(:actor).target if event.association(:actor).loaded?

        event.actor
      end

      def load_parents_by_id
        parent_ids = @group_recordings.filter_map(&:parent_recording_id).uniq
        return {} if parent_ids.empty?

        kept_recordings.where(id: parent_ids)
                       .includes(:recordable, parent_recording: :recordable)
                       .index_by(&:id)
      end

      def load_mount_owners_by_id
        ids = mount_owner_recording_ids
        return {} if ids.empty?

        created_events_for(ids).each_with_object({}) do |event, map|
          map[event.recording_id] ||= event.actor
        end
      end

      def mount_owner_recording_ids
        parents_by_id.values.flat_map { |parent| [parent.id, parent.parent_recording_id] }.compact.uniq
      end

      def created_events_for(ids)
        RecordingStudio::Event.where(recording_id: ids, action: "created")
                              .includes(:actor)
                              .order(:occurred_at, :created_at)
      end

      def mount_owner_for(parent)
        return if parent.blank?

        mount_owners_by_id[parent.id] || mount_owners_by_id[parent.parent_recording_id]
      end
    end
  end
end
