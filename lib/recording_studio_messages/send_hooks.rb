# frozen_string_literal: true

module RecordingStudioMessages
  module SendHooks
    module_function

    def resolve_recipients(message:, actor:, group:, mount:)
      resolver = callable(mount, :recipients)
      return if resolver.blank?

      resolver.call(message: message, actor: actor, group: group, mount: mount)
    end

    def run_after_send(message:, actor:, group:, mount:)
      hook = callable(mount, :after_send)
      return if hook.blank?

      hook.call(message: message, actor: actor, group: group)
    end

    def callable(mount_recording, key)
      options = MountAccess.message_options(mount_recording&.parent_recording&.recordable_type)
      value = options[key]
      return if value.nil?

      raise ArgumentError, "#{key} must be callable" unless value.respond_to?(:call)

      value
    end
  end
end
