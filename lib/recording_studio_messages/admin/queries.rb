# frozen_string_literal: true

module RecordingStudioMessages
  module Admin
    module Queries
      ACCESS_OPTIONS = [{ value: "Members", label: "Members" }, { value: "Inherited", label: "Inherited" }].freeze
      PUBLIC_CONTACT_OPTIONS = [{ value: "Yes", label: "Yes" }, { value: "No", label: "No" }].freeze
      PARENT_JOIN = "INNER JOIN recording_studio_recordings parents " \
                    "ON parents.id = recording_studio_recordings.parent_recording_id"

      module ParentLoader
        def load
          return self if loaded?

          super
          Queries.remember_recordings(records)
          self
        end
      end

      module_function

      def mounts
        kept_mounts.select(mount_select).extending(ParentLoader)
      end

      def conversations
        MessageGroup.joins(recording_join(MESSAGE_GROUP_TYPE, "recording_studio_message_groups"))
                    .joins(center_join).select(conversation_select)
      end

      def contact_requests
        PublicContactIntent.joins(contact_join).select(contact_select)
      end

      def parent_type_options
        parent_type_names.sort.map { |type| { value: type, label: type_label(type) } }
      end

      def key_options
        kept_mounts.distinct.order(:key).pluck(:key).map { |key| { value: key, label: key } }
      end

      def message_center_options
        kept_mount_recordings.map { |recording| message_center_option(recording) }
                             .sort_by { |option| option[:label].to_s }
      end

      def access_options
        ACCESS_OPTIONS
      end

      def public_contact_options
        PUBLIC_CONTACT_OPTIONS
      end

      def filter_parent_type(relation, value)
        with_parents(relation).where("parents.recordable_type = ?", value.to_s)
      end

      def filter_key(relation, value)
        relation.where(key: value.to_s)
      end

      def filter_access(relation, value)
        types = parent_types_with_access(access_mode(value))
        return relation.none if types.empty?

        with_parents(relation).where("parents.recordable_type IN (?)", types)
      end

      def filter_public_contact(relation, value)
        ids = public_contact_recording_ids
        return public_contact_yes(relation, ids) if value.to_s == "Yes"

        public_contact_no(relation, ids)
      end

      def filter_message_center(relation, value)
        relation.where(recording_studio_recordings: { parent_recording_id: value })
      end

      def filter_title(relation, value)
        term = "%#{MessageGroup.sanitize_sql_like(value.to_s.strip)}%"
        relation.where("recording_studio_message_groups.title ILIKE ?", term)
      end

      def parent_label(mount)
        parent = recording_for(mount)&.parent_recording
        return if parent.blank?

        [recordable_name(parent.recordable), type_label(parent.recordable_type)].compact_blank.join(" · ")
      end

      def access_label(mount)
        return "Inherited" if MountAccess.mode(recording_for(mount)) == MountAccess::INHERITED

        "Members"
      end

      def public_contact_label(mount)
        RecordingStudioMessages.public_contact_enabled?(recording_for(mount)) ? "Yes" : "No"
      end

      def membership_label(mount)
        RecordingStudioMessages.membership_locked?(recording_for(mount)) ? "Locked" : "Open"
      end

      def count_attribute(row, name)
        attribute(row, name).to_i
      end

      def tag_list(row)
        attribute(row, "tag_list").to_s
      end

      def message_center_key(row)
        attribute(row, "message_center_key")
      end

      def intent_status(intent)
        return "Converted" if intent.message_group_id.present?
        return "Expired" if intent.expires_at.present? && intent.expires_at <= Time.current

        "Pending"
      end

      def conversation_path(row)
        prefix = mount_prefix
        return if prefix.nil?

        id = recording_id_for(row)
        return if id.blank?

        "#{prefix}/message_groups/#{id}"
      end

      def remember_recordings(mounts)
        found = mount_recordings(mounts.filter_map { |mount| attribute(mount, "recording_id") })
        mounts.each { |mount| assign_recording(mount, found) }
      end

      def recording_for(mount)
        mount.instance_variable_get(:@message_center_recording)
      end

      def kept_mounts
        MessageMount.joins(recording_join(MESSAGE_MOUNT_TYPE, "recording_studio_message_mounts"))
      end

      def mount_select
        ["recording_studio_message_mounts.*", "recording_studio_recordings.id AS recording_id",
         "#{child_count_sql(MESSAGE_GROUP_TYPE)} AS conversation_count"]
      end

      def conversation_select
        ["recording_studio_message_groups.*", "recording_studio_recordings.id AS recording_id",
         "#{child_count_sql(MESSAGE_TYPE)} AS message_count", "#{people_count_sql} AS people_count",
         "#{tags_sql} AS tag_list", "center_mounts.key AS message_center_key"]
      end

      def contact_select
        ["recording_studio_messages_public_contact_intents.*", "contact_mount_rows.key AS message_center_key"]
      end

      def people_count_sql
        child_count_sql(Services::MyGroupRecordings::ACCESS_TYPE)
      end

      def recording_join(type, table)
        "INNER JOIN recording_studio_recordings " \
          "ON recording_studio_recordings.recordable_id = #{table}.id " \
          "AND recording_studio_recordings.recordable_type = #{quote(type)} " \
          "AND #{RecordingStudio.kept_sql('recording_studio_recordings')}"
      end

      def center_join
        "INNER JOIN recording_studio_recordings center_recordings " \
          "ON center_recordings.id = recording_studio_recordings.parent_recording_id " \
          "INNER JOIN recording_studio_message_mounts center_mounts " \
          "ON center_mounts.id = center_recordings.recordable_id " \
          "AND center_recordings.recordable_type = #{quote(MESSAGE_MOUNT_TYPE)}"
      end

      def contact_join
        "LEFT JOIN recording_studio_recordings contact_mounts " \
          "ON contact_mounts.id = recording_studio_messages_public_contact_intents.mount_recording_id " \
          "LEFT JOIN recording_studio_message_mounts contact_mount_rows " \
          "ON contact_mount_rows.id = contact_mounts.recordable_id"
      end

      def child_count_sql(type)
        "(SELECT COUNT(*) FROM recording_studio_recordings children " \
          "WHERE children.parent_recording_id = recording_studio_recordings.id " \
          "AND children.recordable_type = #{quote(type)} AND #{RecordingStudio.kept_sql('children')})"
      end

      def tags_sql
        "(SELECT string_agg(recording_studio_message_group_tags.key, ', ' " \
          "ORDER BY recording_studio_message_group_tags.key) " \
          "FROM recording_studio_message_group_tags " \
          "WHERE recording_studio_message_group_tags.message_group_recording_id = recording_studio_recordings.id)"
      end

      def with_parents(relation)
        return relation if parent_joined?(relation)

        relation.joins(PARENT_JOIN)
      end

      def parent_joined?(relation)
        relation.joins_values.any? do |join|
          join.is_a?(String) && join.include?("recording_studio_recordings parents")
        end
      end

      def parent_type_names
        RecordingStudio::Recording.kept.where(recordable_type: MESSAGE_MOUNT_TYPE).joins(PARENT_JOIN)
                                  .distinct.pluck("parents.recordable_type").compact
      end

      def parent_types_with_access(mode)
        parent_type_names.select { |type| MountAccess.normalize(MountAccess.message_options(type)[:access]) == mode }
      end

      def access_mode(value)
        value.to_s == "Inherited" ? MountAccess::INHERITED : MountAccess::MEMBERS
      end

      def public_contact_recording_ids
        kept_mount_recordings.filter_map do |recording|
          recording.id if RecordingStudioMessages.public_contact_enabled?(recording)
        end
      end

      def public_contact_yes(relation, ids)
        return relation.none if ids.empty?

        relation.where(recording_studio_recordings: { id: ids })
      end

      def public_contact_no(relation, ids)
        return relation if ids.empty?

        relation.where.not(recording_studio_recordings: { id: ids })
      end

      def kept_mount_recordings
        RecordingStudio::Recording.kept.where(recordable_type: MESSAGE_MOUNT_TYPE)
                                  .preload(:recordable, parent_recording: :recordable)
      end

      def message_center_option(recording)
        parent = recording.parent_recording
        label = [recording.recordable&.key, recordable_name(parent&.recordable)].compact_blank.join(" · ")
        { value: recording.id, label: label }
      end

      def mount_recordings(ids)
        RecordingStudio::Recording.where(id: ids).preload(:recordable, parent_recording: :recordable)
                                  .index_by { |recording| recording.id.to_s }
      end

      def assign_recording(mount, found)
        mount.instance_variable_set(:@message_center_recording, found[attribute(mount, "recording_id").to_s])
      end

      def recordable_name(recordable)
        return if recordable.blank?
        return recordable.name if recordable.respond_to?(:name) && recordable.name.present?

        recordable.title if recordable.respond_to?(:title)
      end

      def type_label(recordable_type)
        recordable_type.to_s.demodulize
      end

      def attribute(row, name)
        return row.read_attribute(name) if row.respond_to?(:read_attribute)

        row.public_send(name) if row.respond_to?(name)
      end

      def recording_id_for(row)
        if row.respond_to?(:has_attribute?) && row.has_attribute?("recording_id")
          row.read_attribute("recording_id")
        elsif row.respond_to?(:recording_id)
          row.recording_id
        end
      end

      def mount_prefix
        helpers = route_helpers
        return unless helpers.respond_to?(:recording_studio_messages_path)

        helpers.recording_studio_messages_path
      end

      def route_helpers
        return unless defined?(Rails.application)

        Rails.application&.routes&.url_helpers
      end

      def quote(value)
        MessageMount.connection.quote(value)
      end
    end
  end
end
