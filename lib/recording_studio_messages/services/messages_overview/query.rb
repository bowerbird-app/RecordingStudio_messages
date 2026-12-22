# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessagesOverview
      class Query
        def initialize(actor:, mine:, mounts:, limit:)
          @actor = actor
          @mine = mine
          @mounts = mounts
          @limit = limit
        end

        attr_reader :limit

        def groups
          return @groups if defined?(@groups)

          scope = ranked_scope
          @groups = if scope.nil?
                      []
                    else
                      scope.limit(@limit).preload(
                        :recordable,
                        parent_recording: [:recordable, { parent_recording: :recordable }]
                      ).to_a
                    end
        end

        def unread_count
          scope = ranked_scope
          return 0 if scope.nil?

          MessageReads.unread_relation(scope, actor: @actor)
                      .unscope(:order)
                      .count("DISTINCT recording_studio_recordings.id")
        end

        def ranked_scope
          return @ranked_scope if defined?(@ranked_scope)

          relations = allowed_relations
          @ranked_scope = relations.empty? ? nil : ordered_scope(relations)
        end

        private

        def preview_order
          Arel.sql(InboxCard::MOUNT_PREVIEW_ORDER)
        end

        def base_scope
          RecordingStudio::Recording.unscoped.kept
                                    .where(recordable_type: RecordingStudioMessages::MESSAGE_GROUP_TYPE)
                                    .joins(group_join)
                                    .where.not(recording_studio_message_groups: { last_message_at: nil })
        end

        def ordered_scope(relations)
          base_scope.where(id: union_scope(relations)).order(preview_order)
        end

        def union_scope(relations)
          sql = relations.map { |relation| "(#{relation.to_sql})" }.join(" UNION ")
          RecordingStudio::Recording.unscoped.from(Arel.sql("(#{sql}) AS allowed_recordings"))
                                    .select("allowed_recordings.id")
        end

        def allowed_relations
          return [] if @actor.blank?

          relations = []
          relations << RecordingStudioMessages.my_group_recordings(actor: @actor) if @mine
          @mounts.each { |mount| relations << mount_relation(mount.recording) }
          relations.map { |relation| id_relation(relation) }
        end

        def mount_relation(recording)
          return RecordingStudio::Recording.none unless defined?(RecordingStudioAccessible)

          RecordingStudioAccessible.recordings_for(
            actor: @actor,
            parent_recording: recording,
            minimum_role: :view,
            recordable_type: RecordingStudioMessages::MESSAGE_GROUP_TYPE
          )
        end

        def id_relation(relation)
          relation.except(:includes, :preload, :eager_load, :order, :limit, :offset)
                  .reselect(RecordingStudio::Recording.arel_table[:id])
        end

        def group_join
          quoted = RecordingStudio::Recording.connection.quote(RecordingStudioMessages::MESSAGE_GROUP_TYPE)
          <<~SQL.squish
            INNER JOIN recording_studio_message_groups
              ON recording_studio_message_groups.id = recording_studio_recordings.recordable_id
              AND recording_studio_recordings.recordable_type = #{quoted}
          SQL
        end
      end
    end
  end
end
