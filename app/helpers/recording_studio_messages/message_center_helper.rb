# frozen_string_literal: true

module RecordingStudioMessages
  module MessageCenterHelper
    MODAL_ID = "recording-studio-messages-message-centers"
    FRAME_ID = "messages-message-centers"
    CENTER_PARAM = :center
    THREAD_PARAM = :thread
    PICKER_MODAL_KEY = "recording_studio_messages.picker_modal"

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

      messages_register_centers_way_in unless messages_page_nav_picker?
      messages_register_other_center_page_nav(current_key: current_key)
      messages_picker_modal_markup
    end

    private

    def messages_back_to_here?(path)
      path == request.fullpath || path == request.path
    end

    def messages_register_centers_way_in
      register_page_nav RecordingStudioMessages.message_center_trigger,
                        message_center_routes.message_centers_path,
                        role: :secondary,
                        icon: "chat-bubble-left-right",
                        data: { modal_id: MODAL_ID, message_center_picker: "true" }
    end

    def messages_register_other_center_page_nav(current_key: nil)
      message_center_rows.each do |row|
        next if current_key.present? && row.key.to_s == current_key.to_s

        href = message_center_split_href(row)
        next if href.blank? || messages_centers_way_in_href?(href)

        register_page_nav row.label, href, role: :secondary, icon: row.icon
      end
    end

    def messages_page_nav_picker?
      return false unless respond_to?(:page_nav_items)

      page_nav_items.any? { |item| messages_page_nav_picker_item?(item) }
    end

    def messages_page_nav_picker_item?(item)
      return false if item.component?

      return true if messages_picker_flag?(item.data)
      return true if item.label == RecordingStudioMessages.message_center_trigger &&
                     messages_centers_way_in_href?(item.href)

      false
    end

    def messages_picker_flag?(data)
      return false if data.blank?

      value = data[:message_center_picker] || data["message_center_picker"]
      value.present? && value.to_s != "false"
    end

    def messages_centers_way_in_href?(href)
      uri = URI.parse(href.to_s)
      return false unless uri.path == message_center_routes.message_centers_path

      Rack::Utils.parse_nested_query(uri.query.to_s)[CENTER_PARAM.to_s].blank?
    rescue URI::InvalidURIError
      false
    end

    def messages_picker_modal_markup
      return if request.env[PICKER_MODAL_KEY]

      request.env[PICKER_MODAL_KEY] = true
      render "recording_studio_messages/message_centers/modal",
             rows: message_center_rows,
             title: RecordingStudioMessages.message_center_title
    end
  end
end
