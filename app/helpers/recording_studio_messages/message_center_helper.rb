# frozen_string_literal: true

module RecordingStudioMessages
  module MessageCenterHelper
    MODAL_ID = "recording-studio-messages-message-centers"

    def message_center_picker(label: nil, root: nil, actor: nil)
      render "recording_studio_messages/message_centers/picker",
             label: label.presence || RecordingStudioMessages.message_center_trigger,
             title: RecordingStudioMessages.message_center_title,
             rows: message_center_rows(actor: actor, root: root)
    end

    def message_center_rows(actor: nil, root: nil)
      RecordingStudioMessages.message_centers(
        actor: actor || message_center_actor,
        root: root,
        inbox_path: ->(mount) { message_center_routes.message_groups_path(mount_id: mount.id) },
        mine_path: -> { message_center_routes.my_messages_path }
      )
    end

    def message_center_actor
      return current_messages_actor if respond_to?(:current_messages_actor, true)
      return Current.actor if defined?(Current) && Current.respond_to?(:actor) && Current.actor.present?
      return current_user if respond_to?(:current_user, true) && current_user.present?

      nil
    end

    def message_center_routes
      respond_to?(:message_centers_path) ? self : recording_studio_messages
    end
  end
end
