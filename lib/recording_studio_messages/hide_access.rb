# frozen_string_literal: true

module RecordingStudioMessages
  # Mount-level Access UI hide. When a Messages mount key is listed, the
  # conversation panel omits + Access. Faces still show for anyone who can
  # view the conversation. Grants and membership_locked stay unchanged.
  module HideAccess
    module_function

    def hide_access?(mount_recording)
      return false if mount_recording.blank?
      return false unless mount_recording.recordable_type == MESSAGE_MOUNT_TYPE

      key = mount_recording.recordable&.key
      parent = mount_recording.parent_recording
      return false if key.blank? || parent.blank?

      hidden_keys_for(parent.recordable_type).include?(key.to_s)
    end

    def hide_access_for_group?(group_recording)
      return false if group_recording.blank?
      return false unless group_recording.recordable_type == MESSAGE_GROUP_TYPE

      hide_access?(group_recording.parent_recording)
    end

    def hidden_keys_for(parent_type)
      options = RecordingStudio.capability_options(:messages, for: parent_type) || {}
      MembershipLock.normalize_locked_keys(options[:hide_access], MembershipLock.mount_keys_from(options))
    end
  end
end
