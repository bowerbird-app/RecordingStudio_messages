# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessageCenters
      Entry = Data.define(:label, :hint, :icon, :href, :position, :access, :group_title)
      Row = Data.define(:key, :label, :hint, :icon, :href, :unread_count)
      MINE_KEY = "my_messages"
      DEFAULT_ICON = "inbox"

      def self.entry(**attrs)
        Entry.new(
          label: attrs[:label], hint: attrs[:hint], icon: attrs[:icon],
          href: attrs[:href], position: attrs[:position].to_i, access: attrs[:access],
          group_title: attrs[:group_title]
        )
      end

      def self.call(...)
        new(...).call
      end

      def self.unread_count(...)
        unread_recordings(...).size
      end

      def self.unread_recordings(actor:, mount_recording:)
        return [] if actor.blank? || mount_recording.blank?

        RecordingStudioMessages.viewable_group_recordings(
          actor: actor, mount_recording: mount_recording, unread: true
        )
      end

      def initialize(actor:, root: nil, inbox_path: nil, mine_path: nil)
        @actor = actor
        @mine_path = mine_path
        @query = MessageCenterQuery.new(actor: actor, root: root)
        @presenter = MessageCenterPresenter.new(inbox_path: inbox_path)
      end

      def call
        return [] if @actor.blank?

        [mine_row, *sorted_rows]
      end

      private

      def counted
        @counted ||= @query.visible.index_with { |mount| unread_for(mount) }
      end

      def unread_for(mount)
        self.class.unread_recordings(actor: @actor, mount_recording: mount)
      end

      def sorted_rows
        counted.map { |mount, groups| mount_fields(mount, groups) }
               .sort_by { |fields| sort_key(fields) }
               .map { |fields| to_row(fields) }
      end

      def mount_fields(mount, groups)
        entry = @query.entry_for(mount)
        @presenter.fields(mount, entry).merge(unread_count: groups.size, position: entry&.position || 0)
      end

      def mine_row
        Row.new(
          key: MINE_KEY,
          label: RecordingStudioMessages.message_center_mine_label,
          hint: RecordingStudioMessages.message_center_mine_hint.presence,
          icon: "user",
          href: @presenter.call_path(@mine_path),
          unread_count: mine_unread
        )
      end

      def mine_unread
        skip = counted.values.flatten.to_set(&:id)
        RecordingStudioMessages.my_group_recordings(actor: @actor, unread: true).count do |group|
          skip.exclude?(group.id)
        end
      end

      def sort_key(fields)
        [fields.fetch(:position), fields.fetch(:label).to_s.downcase, fields.fetch(:key)]
      end

      def to_row(fields)
        Row.new(**fields.except(:position))
      end
    end

    class MessageCenterQuery
      def initialize(actor:, root:)
        @actor = actor
        @root = root
      end

      def visible
        mounts = mount_scope.includes(:recordable, :parent_recording).select { |mount| show?(mount) }
        preload_unlabeled_parent_recordables(mounts)
        mounts
      end

      def entry_for(mount)
        key = mount.recordable.key.to_s
        parent_type = mount.parent_recording&.recordable_type.to_s.presence
        registry[[key, parent_type]] || registry[[key, nil]]
      end

      private

      def preload_unlabeled_parent_recordables(mounts)
        parents = mounts.filter_map { |mount| unlabeled_parent(mount) }
        return if parents.empty?

        ActiveRecord::Associations::Preloader.new(records: parents, associations: :recordable).call
      end

      def unlabeled_parent(mount)
        parent = mount.parent_recording
        return if parent.blank?
        return if entry_for(mount)&.label.present?

        parent
      end

      def mount_scope
        scope = RecordingStudio::Recording.unscoped.kept.where(recordable_type: MESSAGE_MOUNT_TYPE)
        return scope if @root.blank?

        scope.where(root_recording_id: root_id)
      end

      def root_id
        return @root.id if @root.respond_to?(:recordable_type)

        @root
      end

      def show?(mount)
        return false if mount.recordable.blank?

        entry = entry_for(mount)
        return entry.access.call(@actor, mount) if entry&.access

        parent_visible?(mount)
      end

      def parent_visible?(mount)
        parent = mount.parent_recording
        return false if parent.blank? || !defined?(RecordingStudioAccessible)

        RecordingStudioAccessible.authorized?(actor: @actor, recording: parent, role: :view)
      end

      def registry
        RecordingStudioMessages.configuration.message_centers
      end
    end

    class MessageCenterPresenter
      def initialize(inbox_path:)
        @inbox_path = inbox_path
      end

      def fields(mount, entry)
        parent = mount.parent_recording
        {
          key: mount.recordable.key.to_s,
          label: label_for(entry, parent),
          hint: hint_for(entry, parent),
          icon: entry&.icon.presence || MessageCenters::DEFAULT_ICON,
          href: href_for(entry, mount)
        }
      end

      def call_path(value)
        return if value.nil?
        return value.call if value.respond_to?(:call)

        value.to_s
      end

      private

      def label_for(entry, parent)
        text = call_with(entry&.label, parent).to_s.strip
        return text if text.present?

        parent_name(parent)
      end

      def hint_for(entry, parent)
        call_with(entry&.hint, parent).to_s.strip.presence
      end

      def href_for(entry, mount)
        value = entry.nil? || entry.href.nil? ? @inbox_path : entry.href
        call_with(value, mount).to_s.presence
      end

      def parent_name(parent)
        recordable = parent&.recordable
        named(recordable, :name) || named(recordable, :title) || Copy.t("message_centers.default_label")
      end

      def named(recordable, method_name)
        return unless recordable.respond_to?(method_name)

        recordable.public_send(method_name).to_s.strip.presence
      end

      def call_with(value, record)
        return if value.nil?
        return value.call(record) if value.respond_to?(:call)

        value
      end
    end
  end
end
