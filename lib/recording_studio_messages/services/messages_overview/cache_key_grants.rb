# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessagesOverview
      class CacheKey
        # Grant stamps for the overview fragment, including trashed rows.
        module Grants
          private

          def grant_stamp
            rows = grant_rows
            "#{rows.size}/#{digest_token(rows.map { |row| grant_pair(row) })}/#{manager_stamp(rows)}"
          end

          def grant_rows
            connection.select_all(grant_sql).to_a
          end

          def grant_pair(row)
            [
              row["id"],
              row["kept_state"],
              row["role"],
              row["depends_on_recording_id"],
              time_token(row["updated_at"])
            ].join(":")
          end

          def manager_stamp(rows)
            ids = rows.filter_map { |row| row["depends_on_recording_id"] }.uniq
            return "none" if ids.empty?

            managers = connection.select_all(manager_sql(ids)).to_a
            digest_token(managers.map { |row| manager_pair(row) })
          end

          def manager_pair(row)
            "#{row['id']}:#{row['kept_state']}:#{row['role']}:#{time_token(row['updated_at'])}"
          end

          def grant_sql
            <<~SQL.squish
              SELECT #{grant_select_sql}
              FROM recording_studio_recordings access_recordings
              INNER JOIN recording_studio_accesses
                ON recording_studio_accesses.id = access_recordings.recordable_id
              WHERE access_recordings.recordable_type = #{quoted(ACCESS_TYPE)}
                AND (#{grant_scope_sql})
              ORDER BY access_recordings.id
            SQL
          end

          def grant_select_sql
            <<~SQL.squish
              access_recordings.id AS id,
              access_recordings.updated_at AS updated_at,
              #{kept_state_sql('access_recordings')} AS kept_state,
              recording_studio_accesses.role AS role,
              recording_studio_accesses.depends_on_recording_id AS depends_on_recording_id
            SQL
          end

          def grant_scope_sql
            clauses = [actor_grant_clause]
            clauses << parent_grant_clause(ancestor_chain_ids)
            scope = query.ranked_scope
            clauses << "access_recordings.parent_recording_id IN (#{ranked_ids_sql(scope)})" if scope
            clauses.join(" OR ")
          end

          def actor_grant_clause
            <<~SQL.squish
              recording_studio_accesses.actor_type = #{quoted(actor_type)}
              AND recording_studio_accesses.actor_id = #{quoted(actor.id)}
            SQL
          end

          def parent_grant_clause(ids)
            return "1=0" if ids.empty?

            "access_recordings.parent_recording_id IN (#{quoted_ids(ids)})"
          end

          def manager_sql(ids)
            <<~SQL.squish
              SELECT #{manager_select_sql}
              FROM recording_studio_recordings manager_recordings
              INNER JOIN recording_studio_accesses manager_accesses
                ON manager_accesses.id = manager_recordings.recordable_id
              WHERE manager_recordings.id IN (#{quoted_ids(ids)})
                AND manager_recordings.recordable_type = #{quoted(ACCESS_TYPE)}
              ORDER BY manager_recordings.id
            SQL
          end

          def manager_select_sql
            <<~SQL.squish
              manager_recordings.id AS id,
              manager_recordings.updated_at AS updated_at,
              #{kept_state_sql('manager_recordings')} AS kept_state,
              manager_accesses.role AS role
            SQL
          end

          def kept_state_sql(table)
            "CASE WHEN #{RecordingStudio.kept_sql(table)} THEN 'kept' ELSE 'gone' END"
          end

          def ancestor_chain_ids
            @ancestor_chain_ids ||= walk_ancestor_ids
          end

          def walk_ancestor_ids
            ids = mounts.map { |mount| mount.recording.id }
            frontier = mounts.filter_map { |mount| mount.recording.parent_recording_id }
            until frontier.empty?
              ids.concat(frontier)
              frontier = next_parent_ids(frontier) - ids
            end
            ids.uniq
          end

          def next_parent_ids(ids)
            connection.select_values(parent_ids_sql(ids))
          end
        end
      end
    end
  end
end
