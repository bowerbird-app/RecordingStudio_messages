# frozen_string_literal: true

module RecordingStudioMessages
  module MessageCenterHelper
    include MessageCenterPageNavHelper

    MODAL_ID = "recording-studio-messages-message-centers"
    FRAME_ID = "messages-message-centers"
    PICKER_FRAME_ID = "messages-message-centers-picker"
    PICKER_LOADING_ROWS = 2
    CENTER_PARAM = :center
    THREAD_PARAM = :thread
    PICKER_MODAL_KEY = "recording_studio_messages.picker_modal"
    PICKER_ROOT_KEY = "recording_studio_messages.picker_root"
    ROWS_KEY = "recording_studio_messages.message_center_rows"

    # actor: stays on the helper so existing calls keep working. The frame lists
    # centers for the signed-in person.
    def message_center_picker(label: nil, root: nil, actor: nil) # rubocop:disable Lint/UnusedMethodArgument
      remember_message_center_picker_root(root)
      render "recording_studio_messages/message_centers/picker",
             label: label.presence || RecordingStudioMessages.message_center_trigger
    end

    def message_center_picker_modal(title: nil, root: nil)
      remember_message_center_picker_root(root)
      return if request.env[PICKER_MODAL_KEY]

      request.env[PICKER_MODAL_KEY] = true
      render "recording_studio_messages/message_centers/modal",
             title: title.presence || RecordingStudioMessages.message_center_title
    end

    def message_center_rows(actor: nil, root: nil)
      actor ||= message_center_actor
      cache = message_center_rows_cache
      key = [message_center_actor_key(actor), message_center_root_key(root)]
      cache[key] ||= RecordingStudioMessages.message_centers(
        actor: actor,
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

    def messages_picker_frame_src(root: message_center_picker_root)
      root_id = message_center_picker_root_id(root)
      return message_center_routes.message_centers_path if root_id.blank?

      message_center_routes.message_centers_path(root_id: root_id)
    end

    def message_center_picker_root
      request.env[PICKER_ROOT_KEY]
    end

    def messages_return_to_path(raw = params[:return_to])
      url = FlatPack::ReturnTo.safe_url(request, raw)
      return if url.blank?
      return url unless url.start_with?("http://", "https://")

      URI.parse(url).request_uri.presence || url
    rescue URI::InvalidURIError
      url
    end

    def messages_back_href
      [
        messages_return_to_path,
        messages_return_to_path(request.referer),
        message_center_routes.message_centers_path
      ].compact.find { |path| !messages_back_to_here?(path) }
    end

    def message_center_split_href(row)
      message_center_routes.message_centers_path(CENTER_PARAM => row.key)
    end

    def messages_center_open_href(row)
      if row.key.to_s == Services::MessageCenters::MINE_KEY
        message_center_routes.my_messages_path
      else
        message_center_routes.message_groups_path(mount_id: row.key)
      end
    end

    def messages_register_center_page_nav(current_key: nil)
      return unless respond_to?(:register_page_nav)

      registered = messages_register_other_center_page_nav(current_key: current_key)
      messages_register_centers_way_in if !registered && !messages_page_nav_picker?
      message_center_picker_modal
    end

    private

    def messages_back_to_here?(path)
      path == request.fullpath || path == request.path
    end

    def remember_message_center_picker_root(root)
      return if root.blank?

      request.env[PICKER_ROOT_KEY] = root
    end

    def message_center_picker_root_id(root)
      return if root.blank?
      return root.id if root.respond_to?(:id)

      root
    end

    def messages_register_other_center_page_nav(current_key: nil)
      dropdown = messages_centers_nav_dropdown(current_key: current_key)
      return if dropdown.blank?

      register_page_nav component: dropdown, role: :secondary
      true
    end
  end
end
