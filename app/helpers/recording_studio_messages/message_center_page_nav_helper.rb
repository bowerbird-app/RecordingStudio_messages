# frozen_string_literal: true

module RecordingStudioMessages
  module MessageCenterPageNavHelper
    private

    def messages_register_centers_way_in
      register_page_nav RecordingStudioMessages.message_center_trigger,
                        message_center_routes.message_centers_path,
                        role: :secondary,
                        icon: "chat-bubble-left-right",
                        data: { modal_id: MessageCenterHelper::MODAL_ID, message_center_picker: "true" }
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

      Rack::Utils.parse_nested_query(uri.query.to_s)[MessageCenterHelper::CENTER_PARAM.to_s].blank?
    rescue URI::InvalidURIError
      false
    end

    def messages_picker_modal_markup
      return if request.env[MessageCenterHelper::PICKER_MODAL_KEY]

      request.env[MessageCenterHelper::PICKER_MODAL_KEY] = true
      render "recording_studio_messages/message_centers/modal",
             rows: message_center_rows,
             title: RecordingStudioMessages.message_center_title
    end
  end
end
