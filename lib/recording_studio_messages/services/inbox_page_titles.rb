# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    # Title inputs for one inbox page: grants, first senders, parents, owners.
    module InboxPageTitles
      def title_for(group_recording)
        titles_by_id[group_recording.id]
      end

      def parent_for(group_recording)
        parents_by_id[group_recording.parent_recording_id]
      end

      private

      def titles_by_id
        @titles_by_id ||= @group_recordings.to_h do |group|
          stored = group.recordable&.title.to_s.strip.presence
          [group.id, stored || GroupTitle.for(group, viewer: @actor, snapshot: snapshot_for(group))]
        end
      end

      def snapshot_for(group)
        parent = parent_for(group)
        GroupTitle::Snapshot.new(
          granted_people: granted_people_by_id[group.id] || [],
          first_sender: first_senders_by_id[group.id],
          parent:,
          parent_parent: parent&.parent_recording,
          inherited: MountAccess.inherited?(parent),
          receivers: receivers_for(group, parent),
          mount_owner: mount_owner_for(parent)
        )
      end

      def receivers_for(group, parent)
        return [] unless MountAccess.inherited?(parent)

        people = granted_people_by_id[group.id] || []
        return [] if people.size >= 2

        GroupTitleReceivers.new(
          group,
          first_senders_by_id[group.id],
          parent:,
          mount_owner: mount_owner_for(parent)
        ).people
      end
    end
  end
end
