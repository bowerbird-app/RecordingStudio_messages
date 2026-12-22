# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessageCenters
      Entry = Data.define(:label, :hint, :icon, :href, :position, :access, :group_title, :notification_type)
      Row = Data.define(:key, :label, :hint, :icon, :href, :unread_count)
      MINE_KEY = "my_messages"
      DEFAULT_ICON = "inbox"

      def self.entry(**attrs)
        Entry.new(
          label: attrs[:label], hint: attrs[:hint], icon: attrs[:icon],
          href: attrs[:href], position: attrs[:position].to_i, access: attrs[:access],
          group_title: attrs[:group_title],
          notification_type: attrs[:notification_type].presence&.to_sym
        )
      end

      def self.entry_for(mount)
        return if mount.blank? || mount.recordable.blank?

        key = mount.recordable.key.to_s
        parent_type = mount.parent_recording&.recordable_type.to_s.presence
        registry = RecordingStudioMessages.configuration.message_centers
        registry[[key, parent_type]] || registry[[key, nil]]
      end

      def self.call(...)
        new(...).call
      end

      def self.unread_count(actor:, mount_recording:)
        return 0 if actor.blank? || mount_recording.blank?

        MessageCenterUnread.count_for(actor:, mount: mount_recording)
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

      def unread_count_for(actor:, mount_recording:)
        self.class.unread_count(actor:, mount_recording:)
      end

      private

      def counted
        @counted ||= unread.counts_by_mount
      end

      def unread
        @unread ||= MessageCenterUnread.new(actor: @actor, mounts: visible_mounts)
      end

      def visible_mounts
        @visible_mounts ||= @query.visible
      end

      def sorted_rows
        counted.map { |mount, unread_count| mount_fields(mount, unread_count) }
               .sort_by { |fields| sort_key(fields) }
               .map { |fields| to_row(fields) }
      end

      def mount_fields(mount, unread_count)
        entry = @query.entry_for(mount)
        @presenter.fields(mount, entry).merge(unread_count:, position: entry&.position || 0)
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
        unread.mine_count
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
        mounts = mount_scope.includes(:recordable, :parent_recording).to_a
        preload_parent_recordables(mounts)
        visible_ids = visible_parent_ids(mounts)
        mounts.select { |mount| show?(mount, visible_ids) }
      end

      def entry_for(mount)
        MessageCenters.entry_for(mount)
      end

      private

      def preload_parent_recordables(mounts)
        parents = mounts.filter_map(&:parent_recording)
        return if parents.empty?

        ActiveRecord::Associations::Preloader.new(records: parents, associations: :recordable).call
      end

      def visible_parent_ids(mounts)
        parents = mounts.filter_map(&:parent_recording).uniq
        return Set.new if parents.empty? || @actor.blank? || !defined?(RecordingStudioAccessible)

        roles = RecordingStudioAccessible.roles_for(actor: @actor, recordings: parents)
        parents.filter_map { |parent| parent.id if view_role?(roles[parent], parent) }.to_set
      end

      def view_role?(role, _parent)
        return false if role.blank?

        RecordingStudio::AccessRoles.satisfies?(role:, minimum_role: :view)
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

      def show?(mount, visible_ids)
        return false if mount.recordable.blank?

        entry = entry_for(mount)
        return entry.access.call(@actor, mount) if entry&.access

        parent_visible?(mount, visible_ids)
      end

      def parent_visible?(mount, visible_ids)
        parent = mount.parent_recording
        return false if parent.blank?

        visible_ids.include?(parent.id)
      end
    end

    class MessageCenterPresenter
      def initialize(inbox_path:)
        @inbox_path = inbox_path
      end

      def fields(mount, entry)
        parent = mount.parent_recording
        {
          key: mount.id.to_s,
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
        recordable = parent&.recordable
        named(recordable, :name) || named(recordable, :title) ||
          call_with(entry&.label, parent).to_s.strip.presence ||
          Copy.t("message_centers.default_label")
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
