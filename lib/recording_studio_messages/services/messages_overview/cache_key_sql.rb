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
              *mount_times(recording),
              recording.kept? ? "kept" : "gone",
              Digest::SHA256.hexdigest(mount.label.to_s)[0, 8]
            ].join(":")
          end

          def mount_times(recording)
            parent = parent_row(recording.parent_recording_id)
            grandparent = parent_row(parent["parent_recording_id"])
            [
              time_token(recording.updated_at),
              time_token(parent["updated_at"]),
              time_token(grandparent["updated_at"])
            ]
          end

          def parent_row(recording_id)
            return {} if recording_id.blank?

            parent_rows[recording_id.to_s] || {}
          end

          def parent_rows
            @parent_rows ||= load_parent_rows
          end

          def load_parent_rows
            ids = mount_parent_ids
            return {} if ids.empty?

            connection.select_all(parent_rows_sql(ids)).to_a.index_by { |row| row["id"].to_s }
          end

          def mount_parent_ids
            parents = mounts.filter_map { |mount| mount.recording.parent_recording_id }
            grandparents = parent_ids_for(parents)
            (parents + grandparents).uniq
          end

          def parent_ids_for(ids)
            return [] if ids.empty?

            connection.select_values(parent_ids_sql(ids))
          end

          def parent_rows_sql(ids)
            <<~SQL.squish
              SELECT id, parent_recording_id, updated_at
              FROM recording_studio_recordings
              WHERE id IN (#{quoted_ids(ids)})
            SQL
          end

          def parent_ids_sql(ids)
            <<~SQL.squish
              SELECT parent_recording_id
              FROM recording_studio_recordings
              WHERE id IN (#{quoted_ids(ids)})
                AND parent_recording_id IS NOT NULL
            SQL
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
              SELECT message_group_recording_id, last_read_at
              FROM recording_studio_message_reads
              WHERE actor_type = #{quoted(actor_type)}
                AND actor_id = #{quoted(actor.id)}
              ORDER BY message_group_recording_id
            SQL
          end

          def ranked_ids_sql(scope)
            scope.unscope(:order).reselect("recording_studio_recordings.id").to_sql
          end
        end
      end
    end
  end
end
