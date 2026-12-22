# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessageCenterUnread
      # SQL for grouped unread counts on listed mounts.
      module Sql
        private

        def grouped_count_sql(union_sql)
          <<~SQL.squish
            SELECT viewable_groups.parent_recording_id AS mount_id,
                   COUNT(DISTINCT viewable_groups.id) AS unread_count
            FROM (#{union_sql}) viewable_groups
            #{unread_group_joins}
            WHERE #{MessageReads::UNREAD_SQL}
            GROUP BY viewable_groups.parent_recording_id
          SQL
        end

        def unread_ids_sql(union_sql)
          <<~SQL.squish
            SELECT DISTINCT viewable_groups.id
            FROM (#{union_sql}) viewable_groups
            #{unread_group_joins}
            WHERE #{MessageReads::UNREAD_SQL}
          SQL
        end

        def unread_group_joins
          [group_recording_join, message_group_join, read_join].join(" ")
        end

        def group_recording_join
          "INNER JOIN recording_studio_recordings ON recording_studio_recordings.id = viewable_groups.id"
        end

        def message_group_join
          type = quoted(MESSAGE_GROUP_TYPE)
          "INNER JOIN recording_studio_message_groups ON recording_studio_message_groups.id = " \
            "recording_studio_recordings.recordable_id AND recording_studio_recordings.recordable_type = #{type}"
        end

        def read_join
          <<~SQL.squish
            LEFT JOIN recording_studio_message_reads
              ON recording_studio_message_reads.message_group_recording_id = recording_studio_recordings.id
             AND recording_studio_message_reads.actor_type = #{quoted(actor_type)}
             AND recording_studio_message_reads.actor_id = #{quoted(@actor.id)}
          SQL
        end
      end
    end
  end
end
