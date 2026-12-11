# frozen_string_literal: true

module RecordingStudioMessages
  module PublicContact
    SESSION_KEY = :recording_studio_messages_public_contact_intent_id
    TAKEN_EMAIL = "That email already has an account. Try signing in."
    RATE_LIMITED = "Give it a minute, then try again."
    USERS_REQUIRED = "Public contact needs Recording Studio Users email codes."
    NO_RECIPIENT = "Nobody can receive this message."

    Outcome = Struct.new(:intent, :group_recording, keyword_init: true) do
      def awaiting_verification?
        intent.present? && group_recording.blank?
      end
    end

    module_function

    def enabled?(mount_recording)
      return false unless contact_mount?(mount_recording)

      key = mount_recording.recordable&.key.to_s
      parent = mount_recording.parent_recording
      return false if key.blank? || parent.blank?

      public_contact_keys_for(parent.recordable_type).include?(key)
    end

    def begin(mount_recording:, name:, email:, body:, current_actor:, request:, session:, tags: nil, source: nil)
      raise Error, Copy.t("errors.not_enabled") unless enabled?(mount_recording)

      mount = live_contact_mount_id!(mount_recording.id)
      text = normalize_body(body)
      checked = Services::MessageGroupTags.normalize_tags(tags)
      return send_now(mount, current_actor, text, tags: checked) if current_actor.present?

      queue_verification(
        mount: mount, name: name, email: email, text: text,
        request: request, session: session, tags: checked, source: source
      )
    end

    def complete(intent:, actor:, session: nil)
      intent.with_lock { complete_locked(intent, actor, session) }
    end
  end
end

require_relative "public_contact/site_name"
require_relative "public_contact/accounts"
require_relative "public_contact/code_delivery"
require_relative "public_contact/delivery"
require_relative "public_contact/inherited"
require_relative "public_contact/verification"
require_relative "public_contact/intake"
require_relative "public_contact/tag_token"
require_relative "public_contact/source_token"
require_relative "public_contact/return_token"
