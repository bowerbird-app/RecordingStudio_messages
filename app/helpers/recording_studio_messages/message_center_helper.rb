# frozen_string_literal: true

module RecordingStudioMessages
  module MessageCenterHelper
    MODAL_ID = "recording-studio-messages-message-centers"
    FRAME_ID = "messages-message-centers"
    CENTER_PARAM = :center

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

    def messages_back_href
      [
        messages_safe_internal_path(params[:return_to]),
        messages_same_origin_referer_path,
        message_center_routes.message_centers_path
      ].compact.find { |path| !messages_back_to_here?(path) }
    end

    def message_center_split_href(row)
      message_center_routes.message_centers_path(CENTER_PARAM => row.key)
    end

    def messages_register_center_page_nav(current_key: nil)
      return unless respond_to?(:register_page_nav)

      message_center_rows.each do |row|
        next if current_key.present? && row.key.to_s == current_key.to_s
        next if row.href.blank?

        register_page_nav row.label, row.href, role: :secondary, icon: row.icon, overflow: true
      end
      nil
    end

    private

    def messages_same_origin_referer_path
      referer = request.referer
      return if referer.blank?

      uri = URI.parse(referer)
      return unless messages_referer_same_origin?(uri)

      messages_safe_internal_path(uri.request_uri.presence || uri.path)
    rescue URI::InvalidURIError
      nil
    end

    def messages_referer_same_origin?(uri)
      return true if uri.host.blank?

      uri.scheme == request.scheme && uri.host == request.host && uri.port == request.port
    end

    def messages_safe_internal_path(value)
      path = value.to_s
      return if path.blank?
      return unless path.start_with?("/")
      return if path.start_with?("//") || path.start_with?("/\\")

      path
    end

    def messages_back_to_here?(path)
      path == request.fullpath || path == request.path
    end
  end
end
