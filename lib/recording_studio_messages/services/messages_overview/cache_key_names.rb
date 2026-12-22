# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessagesOverview
      class CacheKey
        # Names the overview card can show, so a rename misses the fragment.
        module Names
          private

          def name_stamp
            digest_token(display_names)
          end

          def display_names
            (mount_names + row_names).compact.map(&:to_s).sort
          end

          def mount_names
            ancestor_chain_ids.filter_map { |id| recordable_name(recordable_for(id)) }
          end

          def row_names
            groups = query.groups
            return [] if groups.empty?

            page = InboxPage.new(groups, actor:)
            groups.flat_map { |group| names_for(group, page) }
          end

          def names_for(group, page)
            [
              page.title_for(group),
              sender_name(page.latest_for(group)),
              *page.actors_for(group).map { |person| ActorName.for(person) }
            ]
          end

          def sender_name(message)
            return if message.blank?

            ActorName.for(created_actor(message))
          end

          def created_actor(message)
            events = message.association(:events)
            rows = events.loaded? ? events.target : events.scope.where(action: "created").to_a
            rows.select { |event| event.action == "created" }
                .min_by { |event| [event.occurred_at || event.created_at, event.created_at] }
                &.actor
          end

          def recordable_for(recording_id)
            recording = RecordingStudio::Recording.unscoped.includes(:recordable).find_by(id: recording_id)
            recording&.recordable
          end

          def recordable_name(recordable)
            return if recordable.blank?
            return recordable.name if recordable.respond_to?(:name) && recordable.name.present?
            return recordable.title if recordable.respond_to?(:title) && recordable.title.present?

            nil
          end
        end
      end
    end
  end
end
