# frozen_string_literal: true

require "active_record"
require "recording_studio"
require "recording_studio_accessible"
require "recording_studio_attachable"
require "recording_studio_notifications"
require "flat_pack"
require "recording_studio_messages/version"
require "recording_studio_messages/copy"
require "recording_studio_messages/engine_frontend"
require "recording_studio_messages/engine"
require "recording_studio_messages/metrics"
require "recording_studio_messages/admin"
require "recording_studio_messages/configuration"
require "recording_studio/capabilities/messages"
require "recording_studio_messages/membership_lock"
require "recording_studio_messages/hide_access"
require "recording_studio_messages/empty_thread"
require "recording_studio_messages/trusted_write"
require "recording_studio_messages/mount_access"
require "recording_studio_messages/send_hooks"
require "recording_studio_messages/contacts"
require "recording_studio_messages/actor_name"
require "recording_studio_messages/group_title"
require "recording_studio_messages/public_contact"
require "recording_studio_messages/services/ensure_mount"
require "recording_studio_messages/services/create_group_people"
require "recording_studio_messages/services/create_group"
require "recording_studio_messages/services/rename_group"
require "recording_studio_messages/services/list_groups"
require "recording_studio_messages/services/my_group_recordings"
require "recording_studio_messages/services/message_reads"
require "recording_studio_messages/services/seen_by"
require "recording_studio_messages/services/inbox_page_title_loads"
require "recording_studio_messages/services/inbox_page_titles"
require "recording_studio_messages/services/inbox_page"
require "recording_studio_messages/services/inbox_card"
require "recording_studio_messages/inbox_card_registration"
require "recording_studio_messages/services/messages_overview"
require "recording_studio_messages/messages_overview_registration"
require "recording_studio_messages/services/live_recording"
require "recording_studio_messages/services/recording_subtree"
require "recording_studio_messages/services/message_group_tags"
require "recording_studio_messages/services/uploaded_file"
require "recording_studio_messages/services/message_notice"
require "recording_studio_messages/services/viewable_roots"
require "recording_studio_messages/services/message_center_unread_sql"
require "recording_studio_messages/services/message_center_unread"
require "recording_studio_messages/services/message_centers"
require "recording_studio_messages/services/notify_recipient_list"
require "recording_studio_messages/services/notify_granted_actors"
require "recording_studio_messages/services/inbound_reply"
require "recording_studio_messages/composer_action"
require "recording_studio_messages/message_reference_slot"
require "recording_studio_messages/services/auto_link"
require "recording_studio_messages/services/message_reference_fallback"
require "recording_studio_messages/services/visible_message_references"
require "recording_studio_messages/services/message_references"
require "recording_studio_messages/services/send_message_notify"
require "recording_studio_messages/services/client_message_token"
require "recording_studio_messages/services/send_message_persist"
require "recording_studio_messages/services/send_message"

module RecordingStudioMessages
  class Error < StandardError; end
  class NotAuthorized < Error; end
  class PublicContactIpLimited < Error; end

  MESSAGE_MOUNT_TYPE = "RecordingStudioMessages::MessageMount"
  MESSAGE_GROUP_TYPE = "RecordingStudioMessages::MessageGroup"
  MESSAGE_TYPE = "RecordingStudioMessages::Message"
  MESSAGE_RECEIVED_TYPE = :message_received
  MESSAGE_RECEIVED_PERSONAL_TYPE = :message_received_personal
  NOTICE_PARAMS = %i[conversation body].freeze
  NOTICE_SAMPLE = { conversation: "Brand notes", body: "The proof is ready." }.freeze

  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield(configuration) if block_given?
    end

    def ensure_mount(parent_recording, key:, actor: nil)
      Services::EnsureMount.call(parent_recording, key: key, actor: actor)
    end

    def create_group(mount_recording, actor:, title: nil, tags: nil, admin: nil, recipients: nil, body: nil,
                     notification_type: nil)
      Services::CreateGroup.call(
        mount_recording,
        title: title,
        actor: actor,
        tags: tags,
        admin: admin,
        recipients: recipients,
        body: body,
        notification_type: notification_type
      )
    end

    def checked_notification_type(key)
      return if key.nil?

      normalized = key.to_sym
      type = RecordingStudioNotifications.notification_types[normalized]
      raise ArgumentError, "notification type #{normalized.inspect} is not registered" unless type

      declared = Array(type.params).map(&:to_sym)
      return normalized if declared.sort == NOTICE_PARAMS.sort

      raise ArgumentError, "notification type #{normalized.inspect} must declare params conversation and body"
    end

    def workspace_notification_type(group_recording, explicit: nil)
      return checked_notification_type(explicit) if explicit.present?

      center_type = message_center_notification_type(group_recording)
      checked_notification_type(center_type) if center_type
    end

    def message_center_notification_type(group_recording)
      mount = group_recording&.parent_recording
      Services::MessageCenters.entry_for(mount)&.notification_type
    end

    def check_center_notification_type!(mount_recording, explicit: nil)
      return if explicit.present?

      checked_notification_type(Services::MessageCenters.entry_for(mount_recording)&.notification_type)
    end

    def rename_group(group_recording:, title:, actor:)
      Services::RenameGroup.call(group_recording: group_recording, title: title, actor: actor)
    end

    def tagged_group_recordings(mount_recording:, tags:)
      Services::MessageGroupTags.recordings_for_mount(mount_recording, tags)
    end

    def send_message(...)
      Services::SendMessage.call(...)
    end

    def register_composer_action(key, **)
      configuration.composer_actions[key.to_s] = ComposerAction.from_register(key, **)
    end

    def register_message_embed(recordable_type, partial:)
      configuration.message_embeds[embed_type_name(recordable_type)] = partial
    end

    def composer_actions_for(group, actor, mount)
      configuration.composer_actions.values.select { |action| action.allowed?(group, actor, mount) }
    end

    def message_embed_partial(recordable_type)
      configuration.message_embeds[embed_type_name(recordable_type)]
    end

    def visible_message_references(...)
      Services::MessageReferences.visible_for(...)
    end

    def preview_text(body, references: [])
      Services::MessageReferences.fallback_body(body, references)
    end

    def auto_link(text)
      Services::AutoLink.call(text)
    end

    def granted_actors(group_recording)
      return [] unless defined?(RecordingStudioAccessible)
      return [] if group_recording.blank?

      RecordingStudioAccessible.access_recordings_for(group_recording).filter_map do |access_recording|
        access_recording.recordable&.actor
      end
    end

    def tag(group_recording, key:, recording:)
      Services::MessageGroupTags.tag(group_recording, key: key, recording: recording)
    end

    def untag(group_recording, key:, recording: nil)
      Services::MessageGroupTags.untag(group_recording, key: key, recording: recording)
    end

    def viewable_group_recordings(actor:, mount_recording: nil, tags: nil, unread: false, after: nil, limit: nil)
      Services::ListGroups.call(
        actor: actor,
        mount_recording: mount_recording,
        tags: tags,
        unread: unread,
        after: after,
        limit: limit
      )
    end

    def my_group_recordings(...)
      Services::MyGroupRecordings.call(...)
    end

    def mark_read(...)
      Services::MessageReads.mark_read(...)
    end

    def unread?(...)
      Services::MessageReads.unread?(...)
    end

    def unread_count(actor:, mount_recording: nil)
      if mount_recording
        Services::MessageCenters.unread_count(actor:, mount_recording:)
      else
        Services::MessageReads.unread_count(actor:)
      end
    end

    def message_centers(...)
      Services::MessageCenters.call(...)
    end

    def register_message_center(key, parent_type: nil, **attrs)
      entry = Services::MessageCenters.entry(**attrs)
      configuration.message_centers[[key.to_s, parent_type.to_s.presence]] = entry
      register_center_reply_handler!(entry.notification_type)
      entry
    end

    def message_center_title
      message_center_copy(:message_center_title, "message_centers.title")
    end

    def message_center_trigger
      message_center_copy(:message_center_trigger, "message_centers.trigger")
    end

    def message_center_mine_label
      message_center_copy(:message_center_mine_label, "message_centers.mine_label")
    end

    def message_center_mine_hint
      message_center_copy(:message_center_mine_hint, "message_centers.mine_hint")
    end

    def message_center_empty
      message_center_copy(:message_center_empty, "message_centers.empty")
    end

    def seen_by(...)
      Services::SeenBy.call(...)
    end

    def message_recordings(group_recording)
      return RecordingStudio::Recording.none if group_recording.blank?

      RecordingStudio::Recording.unscoped.kept.where(
        parent_recording_id: group_recording.id,
        recordable_type: MESSAGE_TYPE
      ).includes(:recordable, events: :actor).order(:created_at)
    end

    def latest_message_recording(group_recording)
      message_recordings(group_recording).except(:includes).reorder(created_at: :desc, id: :desc).first
    end

    def register_integration!
      register_messages_capability!
      register_message_received_type!
      register_message_received_personal_type!
      register_message_received_reply_handler!
      MembershipLock.install_authorizer_wrap!
    end

    def public_contact_enabled?(mount_recording)
      PublicContact.enabled?(mount_recording)
    end

    def begin_public_contact(mount_recording:, name:, email:, body:, current_actor:, request:, session:, tags: nil,
                             source: nil)
      PublicContact.begin(
        mount_recording:, name:, email:, body:, current_actor:, request:, session:, tags:, source:
      )
    end

    def complete_public_contact(intent:, actor:, session: nil)
      PublicContact.complete(intent: intent, actor: actor, session: session)
    end

    def membership_locked?(mount_recording)
      MembershipLock.membership_locked?(mount_recording)
    end

    def membership_locked_for_group?(group_recording)
      MembershipLock.membership_locked_for_group?(group_recording)
    end

    def hide_access?(mount_recording)
      HideAccess.hide_access?(mount_recording)
    end

    def hide_access_for_group?(group_recording)
      HideAccess.hide_access_for_group?(group_recording)
    end

    def empty_thread_copy(group_recording)
      EmptyThread.copy_for_group(group_recording)
    end

    def allow_membership_change(&)
      MembershipLock.allow_membership_change(&)
    end

    def trusted_write(...)
      TrustedWrite.trusted_write(...)
    end

    def trusted_write_context
      TrustedWrite.context
    end

    def register_messages_capability!
      RecordingStudio.register_capability(
        :messages,
        recording_methods: RecordingStudio::Capabilities::Messages::RecordingMethods,
        source: "recording_studio_messages",
        child_recordables: [MESSAGE_MOUNT_TYPE]
      )
    end

    def register_message_received_type!
      return if RecordingStudioNotifications.notification_types.registered?(MESSAGE_RECEIVED_TYPE)

      RecordingStudioNotifications.register_notification_type(
        MESSAGE_RECEIVED_TYPE,
        **message_received_type_options
      )
    end

    def register_message_received_personal_type!
      return unless personal_notices_supported?

      RecordingStudioNotifications.register_notification_type(
        MESSAGE_RECEIVED_PERSONAL_TYPE,
        **personal_type_options
      )
    end

    def register_message_received_reply_handler!
      register_message_received_personal_type!
      return unless RecordingStudioNotifications.respond_to?(:register_reply_handler)

      handler = inbound_reply_handler
      RecordingStudioNotifications.register_reply_handler(MESSAGE_RECEIVED_TYPE, &handler)
      if personal_notices_supported?
        RecordingStudioNotifications.register_reply_handler(MESSAGE_RECEIVED_PERSONAL_TYPE, &handler)
      end
      register_center_reply_handlers!
    end

    def inbound_reply_handler
      lambda { |notification:, recipient:, body:, attachments:|
        Services::InboundReply.call(notification:, recipient:, body:, attachments:)
      }
    end

    def register_center_reply_handlers!
      configuration.message_centers.each_value do |entry|
        register_center_reply_handler!(entry.notification_type)
      end
    end

    def register_center_reply_handler!(notification_type)
      return if notification_type.blank?
      return unless RecordingStudioNotifications.respond_to?(:register_reply_handler)

      RecordingStudioNotifications.register_reply_handler(notification_type, &inbound_reply_handler)
    end

    def personal_notices_supported?
      return false unless defined?(RecordingStudioAccessible)

      authorization = RecordingStudioNotifications::Services::NotificationAuthorization
      authorization.respond_to?(:visible_for_reply?)
    rescue NameError
      false
    end

    def email_channel_registered?
      return false unless RecordingStudioNotifications.respond_to?(:channels)

      RecordingStudioNotifications.channels.registered?(:email)
    rescue StandardError
      false
    end

    def personal_default_channels
      email_channel_registered? ? %i[in_app email] : [:in_app]
    end

    def thread_key_supported?
      notify_accepts?(:thread_key)
    end

    def recording_supported?
      notify_accepts?(:recording)
    end

    def notify_accepts?(keyword)
      parameters = RecordingStudioNotifications::Services::Notify.instance_method(:initialize).parameters
      parameters.any? { |_, name| name == keyword }
    rescue NameError
      false
    end

    def message_center_copy(setting, key)
      configuration.public_send(setting).presence || Copy.t(key)
    end

    def embed_type_name(recordable_type)
      return recordable_type.name if recordable_type.is_a?(Class)

      recordable_type.to_s
    end

    def message_received_type_options
      audience_type_options("message_received").merge(
        default_channels: [:in_app],
        scope: :root
      )
    end

    def personal_type_options
      audience_type_options("message_received_personal").merge(
        default_channels: personal_default_channels,
        scope: :global
      )
    end

    def audience_type_options(name)
      catalog(name).merge(
        body_key: "#{Copy::PREFIX}.notices.body",
        params: NOTICE_PARAMS,
        sample_params: NOTICE_SAMPLE
      )
    end

    def catalog(name)
      {
        label_key: "#{Copy::PREFIX}.notifications.#{name}.label",
        description_key: "#{Copy::PREFIX}.notifications.#{name}.description",
        title_key: "#{Copy::PREFIX}.notices.title",
        trigger_key: "#{Copy::PREFIX}.notifications.#{name}.trigger",
        icon: :chat_bubble_left,
        category: :messages,
        available_channels: %i[in_app email push]
      }
    end
    private :audience_type_options, :catalog
  end
end

require "recording_studio_messages/mcp_copy"
