# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    # SQL unread counts for listed message centers and the leftover My Messages row.
    class MessageCenterUnread
      include Sql

      def initialize(actor:, mounts:)
        @actor = actor
        @mounts = mounts
      end

      def counts_by_mount
        return {} if @mounts.empty?

        counts = grouped_counts
        @mounts.index_with { |mount| counts[mount.id.to_s] || 0 }
      end

      def mine_count
        skip_ids = unread_group_ids
        scope = unread_mine_scope
        scope = scope.where.not(id: skip_ids) if skip_ids.any?
        scope.count
      end

      def self.count_for(actor:, mount:)
        new(actor:, mounts: [mount]).count_for_mount(mount)
      end

      def count_for_mount(mount)
        relation = viewable_group_relation(mount)
        return 0 if relation.nil?

        unread_scope(relation).count("DISTINCT recording_studio_recordings.id")
      end

      private

      def grouped_counts
        union_sql = viewable_group_union_sql
        return {} if union_sql.blank?

        connection.select_all(grouped_count_sql(union_sql)).to_h do |row|
          [row["mount_id"].to_s, row["unread_count"].to_i]
        end
      end

      def unread_group_ids
        union_sql = viewable_group_union_sql
        return [] if union_sql.blank?

        connection.select_values(unread_ids_sql(union_sql))
      end

      def viewable_group_union_sql
        return @viewable_group_union_sql if defined?(@viewable_group_union_sql)

        relations = @mounts.filter_map { |mount| viewable_group_relation(mount) }
        @viewable_group_union_sql = union_sql_for(relations)
      end

      def union_sql_for(relations)
        return if relations.empty?

        relations.map { |relation| "(#{relation.to_sql})" }.join(" UNION ALL ")
      end

      def viewable_group_relation(mount)
        return unless defined?(RecordingStudioAccessible)

        relation = RecordingStudioAccessible.recordings_for(
          actor: @actor,
          parent_recording: mount,
          minimum_role: :view,
          recordable_type: MESSAGE_GROUP_TYPE
        )
        relation.except(:includes, :preload, :eager_load, :order, :limit, :offset).reselect(viewable_select)
      end

      def viewable_select
        "recording_studio_recordings.id, recording_studio_recordings.parent_recording_id"
      end

      def unread_scope(relation)
        scope = RecordingStudio::Recording.unscoped.kept
                                          .where(id: relation.reselect("recording_studio_recordings.id"))
                                          .joins(group_join)
        MessageReads.unread_relation(scope, actor: @actor).unscope(:order)
      end

      def unread_mine_scope
        RecordingStudioMessages.my_group_recordings(actor: @actor, unread: true)
                               .except(:includes, :preload, :eager_load)
                               .unscope(:order)
      end

      def group_join
        type = quoted(MESSAGE_GROUP_TYPE)
        "INNER JOIN recording_studio_message_groups ON recording_studio_message_groups.id = " \
          "recording_studio_recordings.recordable_id AND recording_studio_recordings.recordable_type = #{type}"
      end

      def actor_type
        RecordingStudioAccessible::ActorType.for(@actor)
      end

      def quoted(value)
        connection.quote(value)
      end

      def connection
        RecordingStudio::Recording.connection
      end
    end
  end
end
