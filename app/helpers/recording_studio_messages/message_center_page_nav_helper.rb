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

    def messages_centers_nav_dropdown(current_key: nil)
      return unless defined?(FlatPack::Button::Dropdown::Component)

      items = messages_centers_nav_dropdown_items(current_key: current_key)
      return if items.empty?

      messages_build_centers_dropdown(current_key, items)
    end

    def messages_centers_switcher_label(current_key)
      return RecordingStudioMessages.message_center_title if current_key.blank?

      row = message_center_rows.find { |center| center.key.to_s == current_key.to_s }
      row&.label.presence || RecordingStudioMessages.message_center_title
    end

    def messages_centers_nav_dropdown_items(current_key: nil)
      [messages_centers_picker_menu_item, *messages_other_center_menu_items(current_key)].compact
    end

    def messages_build_centers_dropdown(current_key, items)
      FlatPack::Button::Dropdown::Component.new(
        text: messages_centers_switcher_label(current_key),
        style: :ghost,
        icon: "chat-bubble-left-right",
        show_chevron: true
      ).tap { |dropdown| items.each { |item| dropdown.menu_item(**item) } }
    end

    def messages_centers_picker_menu_item
      return if messages_page_nav_picker?

      {
        text: RecordingStudioMessages.message_center_trigger,
        href: message_center_routes.message_centers_path,
        icon: "chat-bubble-left-right",
        data: { modal_id: MessageCenterHelper::MODAL_ID, message_center_picker: "true" }
      }
    end

    def messages_other_center_menu_items(current_key)
      message_center_rows.filter_map { |row| messages_center_menu_item(row, current_key) }
    end

    def messages_center_menu_item(row, current_key)
      return if current_key.present? && row.key.to_s == current_key.to_s

      href = message_center_split_href(row)
      return if href.blank? || messages_centers_way_in_href?(href)

      { text: row.label, href: href, icon: row.icon }
    end

    def message_center_rows_cache
      return (@message_center_rows_cache ||= {}) unless respond_to?(:request) && request

      request.env[MessageCenterHelper::ROWS_KEY] ||= {}
    end

    def message_center_actor_key(actor)
      actor.respond_to?(:id) ? "#{actor.class.name}/#{actor.id}" : actor.presence || "none"
    end

    def message_center_root_key(root)
      root.respond_to?(:id) ? root.id.to_s : root.presence || "none"
    end
  end
end
