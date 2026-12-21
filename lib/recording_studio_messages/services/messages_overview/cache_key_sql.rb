# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessagesOverview
      class CacheKey
        # SQL stamps for the overview fragment key.
        module Sql
          private

          def actor_token
            "#{actor.class.name}/#{actor.id}"
          end

          def mine_token
            mine? ? "mine" : "mounts"
          end

          def limit_token
            limit.to_s
          end

          def title_token
            text = Sources.call_with(options[:title], @context).to_s.strip
            Digest::SHA256.hexdigest(text)[0, 12]
          end

          def mount_token
            mounts.map { |mount| mount_entry(mount) }.join(",")
          end

          def mount_entry(mount)
            recording = mount.recording
            [
              recording.id,
              time_token(recording.updated_at),
              recording.kept? ? "kept" : "trashed",
              Digest::SHA256.hexdigest(mount.label.to_s)[0, 8]
            ].join(":")
          end

          def visible_sql(scope)
            ids_sql = ranked_ids_sql(scope)
            <<~SQL.squish
              SELECT COUNT(*) AS count,
                     MAX(recording_studio_message_groups.last_message_at) AS latest_message_at,
                     MAX(recording_studio_recordings.updated_at) AS latest_group_at
              FROM recording_studio_recordings
              #{group_join_sql}
              WHERE recording_studio_recordings.id IN (#{ids_sql})
            SQL
          end

          def group_join_sql
            <<~SQL.squish
              INNER JOIN recording_studio_message_groups
                ON recording_studio_message_groups.id = recording_studio_recordings.recordable_id
               AND recording_studio_recordings.recordable_type = #{quoted(MESSAGE_GROUP_TYPE)}
            SQL
          end

          def read_sql
            <<~SQL.squish
              SELECT COUNT(*) AS count,
                     MAX(last_read_at) AS latest_read_at,
                     MAX(updated_at) AS latest_read_updated_at
              FROM recording_studio_message_reads
              WHERE actor_type = #{quoted(actor_type)}
                AND actor_id = #{quoted(actor.id)}
            SQL
          end

          def actor_grant_sql
            grant_count_sql(actor_grant_where)
          end

          def actor_grant_where
            <<~SQL.squish
              INNER JOIN recording_studio_accesses
                ON recording_studio_accesses.id = access_recordings.recordable_id
              WHERE access_recordings.recordable_type = #{quoted(ACCESS_TYPE)}
                AND #{RecordingStudio.kept_sql('access_recordings')}
                AND recording_studio_accesses.actor_type = #{quoted(actor_type)}
                AND recording_studio_accesses.actor_id = #{quoted(actor.id)}
            SQL
          end

          def visible_group_grant_sql
            scope = query.ranked_scope
            return empty_grant_sql if scope.nil?

            parent_grant_sql("access_recordings.parent_recording_id IN (#{ranked_ids_sql(scope)})")
          end

          def mount_grant_sql
            ids = mount_and_parent_ids
            return empty_grant_sql if ids.empty?

            quoted_ids = ids.map { |id| quoted(id) }.join(", ")
            parent_grant_sql("access_recordings.parent_recording_id IN (#{quoted_ids})")
          end

          def parent_grant_sql(parent_sql)
            grant_count_sql(parent_grant_where(parent_sql))
          end

          def grant_count_sql(where_sql)
            <<~SQL.squish
              SELECT COUNT(*) AS count,
                     MAX(access_recordings.updated_at) AS latest_grant_at
              FROM recording_studio_recordings access_recordings
              #{where_sql}
            SQL
          end

          def parent_grant_where(parent_sql)
            <<~SQL.squish
              WHERE access_recordings.recordable_type = #{quoted(ACCESS_TYPE)}
                AND #{RecordingStudio.kept_sql('access_recordings')}
                AND #{parent_sql}
            SQL
          end

          def empty_grant_sql
            "SELECT 0 AS count, NULL AS latest_grant_at"
          end

          def ranked_ids_sql(scope)
            scope.unscope(:order).reselect("recording_studio_recordings.id").to_sql
          end
        end
      end
    end
  end
end
