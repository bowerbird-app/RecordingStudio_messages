# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessagesOverview
      class Labels
        def initialize(actor:, mine:, mounts:)
          @actor = actor
          @mine = mine
          @mounts_by_id = mounts.index_by { |mount| mount.recording.id }
          @mounts = mounts
        end

        def pair(group)
          mount = @mounts_by_id[group.parent_recording_id]
          return [label_for(mount), nil] if mount
          return [Copy.t("message_centers.mine_label"), :my_messages] if @mine

          [Copy.t("message_centers.default_label"), nil]
        end

        private

        def label_for(mount)
          mount.label || derived[mount.recording.id]
        end

        def derived
          @derived ||= @mounts.to_h { |mount| [mount.recording.id, center_label(mount.recording)] }
        end

        def center_label(recording)
          preload_recordable(recording)
          preload_recordable(recording.parent_recording)
          entry = center_query.entry_for(recording)
          MessageCenterPresenter.new(inbox_path: nil).fields(recording, entry).fetch(:label)
        end

        def center_query
          @center_query ||= MessageCenterQuery.new(actor: @actor, root: nil)
        end

        def preload_recordable(recording)
          return if recording.blank? || recording.association(:recordable).loaded?

          ActiveRecord::Associations::Preloader.new(records: [recording], associations: :recordable).call
        end
      end
    end
  end
end
