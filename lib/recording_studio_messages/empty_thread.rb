# frozen_string_literal: true

module RecordingStudioMessages
  # Mount-level empty conversation copy from Messages.to `empty_thread:`.
  # Omit the option to keep inbox.empty_thread. Title and hint may be i18n
  # keys or strings.
  module EmptyThread
    CopyLine = Struct.new(:title, :hint, keyword_init: true)

    module_function

    def copy_for_group(group_recording)
      copy_for_mount(group_recording&.parent_recording)
    end

    def copy_for_mount(mount_recording)
      spec = spec_for(mount_recording)
      return default if spec.blank?

      CopyLine.new(
        title: resolve(spec[:title]) || Copy.t("inbox.empty_thread"),
        hint: resolve(spec[:hint])
      )
    end

    def default
      CopyLine.new(title: Copy.t("inbox.empty_thread"), hint: nil)
    end

    def spec_for(mount_recording)
      raw = raw_option(mount_recording)
      return if raw.blank?

      title_hint_spec(raw)
    end

    def raw_option(mount_recording)
      return if mount_recording.blank?
      return unless mount_recording.recordable_type == MESSAGE_MOUNT_TYPE

      parent = mount_recording.parent_recording
      return if parent.blank?

      options = RecordingStudio.capability_options(:messages, for: parent.recordable_type) || {}
      options[:empty_thread]
    end

    def title_hint_spec(raw)
      return unless raw.respond_to?(:[])

      title = raw[:title] || raw["title"]
      hint = raw[:hint] || raw["hint"]
      return if title.blank? && hint.blank?

      { title: title, hint: hint }
    end

    def resolve(value)
      return if value.blank?

      str = value.to_s
      return I18n.t(str) if I18n.exists?(str)

      relative = str.delete_prefix("#{Copy::PREFIX}.")
      return Copy.t(relative) if I18n.exists?("#{Copy::PREFIX}.#{relative}")

      str
    end
  end
end
