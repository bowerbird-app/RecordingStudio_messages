# frozen_string_literal: true

module RecordingStudioMessages
  module InboxHelper
    include CopyHelper

    def messages_inbox_title(mount_recording)
      parent = mount_recording&.parent_recording&.recordable
      return parent.name if parent.respond_to?(:name) && parent.name.present?
      return parent.title if parent.respond_to?(:title) && parent.title.present?

      Copy.t("inbox.title")
    end

    def messages_overview_card(actor: nil, title: nil, mine: true, mounts: [],
                               limit: Services::MessagesOverview::PREVIEW_LIMIT)
      render RecordingStudioMessages::MessagesOverview.new(
        title: title,
        actor: actor || inbox_actor,
        mine: mine,
        mounts: mounts,
        limit: limit
      )
    end

    def messages_inbox_card(title:, actor: nil, mine: false, mount: nil, limit: Services::InboxCard::PREVIEW_LIMIT)
      render RecordingStudioMessages::InboxCard.new(
        title: title,
        actor: actor || inbox_actor,
        mine: mine,
        mount: mount,
        limit: limit
      )
    end

    def messages_inbox_rows(group_recordings, selected: nil, inbox: nil, actor: nil)
      page = inbox_page_for(group_recordings, actor: actor)
      Array(group_recordings).filter_map do |group_recording|
        row = messages_inbox_row(group_recording, selected: selected, inbox: inbox, page: page)
        row if messages_inbox_row_complete?(row)
      end
    end

    def messages_unread_count(actor = current_messages_actor)
      RecordingStudioMessages.unread_count(actor: actor)
    end

    def messages_unread_badge_id
      "messages-unread-badge"
    end

    def messages_inbox_unread_dot_id(group_recording)
      "messages-unread-dot-#{group_recording.id}"
    end

    def messages_inbox_title_id(group_recording)
      "messages-inbox-title-#{group_recording.id}"
    end

    def messages_inbox_row(group_recording, selected: nil, inbox: nil, page: nil)
      latest = inbox_latest_message(group_recording, page)
      messages_inbox_row_arguments(group_recording, latest, selected: selected, inbox: inbox, page: page)
    end

    def messages_inbox_row_complete?(row)
      row[:chat_group_name].present? && row[:latest_preview].present?
    end

    def messages_inbox_row_arguments(group_recording, latest, selected: nil, inbox: nil, page: nil)
      unread = inbox_unread?(group_recording, page) == true
      active = selected_inbox_row?(group_recording, selected)
      name = messages_inbox_group_name(group_recording, page: page)
      {
        chat_group_name: name,
        latest_sender: messages_inbox_row_sender(group_recording, latest, inbox: inbox, page: page),
        latest_preview: inbox_latest_preview(group_recording, latest, page),
        latest_at: latest && message_timestamp(latest),
        avatar_items: messages_inbox_avatar_items(group_recording, page: page, unread: unread),
        leading: messages_inbox_unread_dot(group_recording, unread: unread, page: page),
        active: active,
        data: { unread: unread },
        title_frame_id: messages_inbox_title_id(group_recording)
      }.merge(messages_inbox_row_link(group_recording, inbox: inbox, active: active, name: name))
    end

    def messages_can_start_conversation?(mount, actor: nil)
      actor ||= inbox_actor
      RecordingStudioMessages::Contacts.can_start?(mount: mount, actor: actor)
    end

    def messages_new_conversation_modal_id(mount)
      "messages-new-conversation-#{mount.id}"
    end

    def messages_create_conversation_path
      if respond_to?(:message_groups_path)
        message_groups_path
      else
        recording_studio_messages.message_groups_path
      end
    end

    def messages_contacts_path(mount, query: nil)
      query_params = { mount_id: mount.id }
      query_params[:q] = query if query.present?
      if respond_to?(:contacts_message_groups_path)
        contacts_message_groups_path(query_params)
      else
        recording_studio_messages.contacts_message_groups_path(query_params)
      end
    end

    def messages_new_conversation_button(mount)
      label = Copy.t("inbox.new")
      {
        text: label,
        icon: "plus",
        icon_only: true,
        round: true,
        style: :ghost,
        size: :sm,
        type: :button,
        title: label,
        aria: { label: label },
        data: { modal_id: messages_new_conversation_modal_id(mount) }
      }
    end

    def messages_unread_filter_button(unread_filter:)
      on = ActiveModel::Type::Boolean.new.cast(unread_filter) == true
      label = messages_unread_filter_label(on)
      {
        icon: "bell-alert",
        icon_only: true,
        round: true,
        size: :sm,
        style: :ghost,
        href: messages_unread_filter_href(filtered: !on),
        current: on,
        icon_variant: on ? :solid : :outline,
        title: label,
        aria: { label: label, pressed: on }
      }
    end

    def messages_unread_filter_href(filtered:)
      query = request.query_parameters.stringify_keys.except("after_id", "unread")
      query = query.merge("unread" => 1) if filtered
      messages_unread_filter_thread_href(query) ||
        messages_unread_filter_index_path(query.except("id", "group_id"))
    end

    def messages_unread_filter_thread_href(query)
      id = params[:id].presence
      return if id.blank?

      case controller_name
      when "message_groups"
        message_group_path(id, query.except("id", "group_id"))
      when "my_messages"
        my_message_path(id, query.except("id", "group_id"))
      end
    end

    def messages_unread_filter_index_path(query)
      case controller_name
      when "my_messages"
        my_messages_path(query)
      when "message_groups"
        query = query.merge("mount_id" => query["mount_id"].presence || @mount_recording&.id)
        message_groups_path(query)
      else
        url_for(query.merge(only_path: true))
      end
    end

    def messages_picker_unread_filter_button(unread_filter:)
      on = ActiveModel::Type::Boolean.new.cast(unread_filter) == true
      messages_unread_filter_button(unread_filter: unread_filter).merge(
        href: messages_picker_unread_filter_href(filtered: !on),
        data: { turbo_frame: MessageCenterHelper::FRAME_ID, turbo_action: "advance" }
      )
    end

    def messages_picker_unread_filter_href(filtered:)
      query = request.query_parameters.stringify_keys.except("after_id", "unread", "id", "group_id")
      query = query.merge("unread" => 1) if filtered
      message_centers_path(messages_picker_unread_location(query))
    end

    def messages_picker_unread_location(query)
      center = query[MessageCenterHelper::CENTER_PARAM.to_s].presence || @selected_row&.key
      query = query.merge(MessageCenterHelper::CENTER_PARAM.to_s => center) if center.present?
      thread = query[MessageCenterHelper::THREAD_PARAM.to_s].presence || @group_recording&.id
      query = query.merge(MessageCenterHelper::THREAD_PARAM.to_s => thread) if thread.present?
      query
    end

    def messages_list_toolbar(mount:, actor:)
      return unless actor && (mount || mount.nil?)

      nil
    end

    def messages_list_header_title(mount:, actor:)
      return unless actor

      messages_default_list_header_title(mount)
    end

    def messages_default_list_header_title(mount)
      return messages_t("inbox.my_title") if mount.nil?

      messages_inbox_title(mount)
    end

    def messages_center_document_title(text)
      text = text.to_s
      return if text.blank?

      script = javascript_tag(
        "document.title = #{ERB::Util.json_escape(text.to_json)}",
        nonce: true
      )
      content_for(:head, script)
    end

    def messages_unread_filter_label(unread_filter)
      key = unread_filter ? "inbox.filter_show_all" : "inbox.filter_unread_only"
      messages_t(key)
    end

    def messages_inbox_row_sender(group_recording, latest, inbox: nil, page: nil)
      return messages_inbox_mount_name(group_recording, page: page) if inbox == :my_messages

      messages_inbox_latest_sender(latest)
    end

    def messages_inbox_row_link(group_recording, inbox: nil, active: false, name: nil)
      href = messages_inbox_href(group_recording, inbox: inbox)
      name ||= messages_inbox_group_name(group_recording)
      data = inbox == :my_messages ? { turbo_stream: true } : { turbo_frame: messages_message_center_panel_id }

      {
        href: href,
        link_arguments: {
          title: name,
          data: data,
          aria: { current: (active ? "page" : nil) }
        }
      }
    end

    def messages_inbox_unread_dot(group_recording, unread:, page: nil)
      render(
        "recording_studio_messages/message_groups/inbox_unread_dot",
        group_recording: group_recording,
        unread: unread,
        page: page
      )
    end

    def selected_inbox_row?(group_recording, selected)
      selected.present? && selected.id.to_s == group_recording.id.to_s
    end

    def messages_inbox_group_name(group_recording, page: nil)
      return page.title_for(group_recording) if page.respond_to?(:title_for)

      RecordingStudioMessages::GroupTitle.for(group_recording, viewer: inbox_actor)
    end

    def messages_inbox_latest_sender(latest)
      sender = latest && message_sender_for(latest)
      sender && message_sender_name(sender)
    end

    def messages_can_view_workspace?(group_recording)
      return true if group_recording.blank? || viewable_root_ids.nil?

      viewable_root_ids.include?(group_recording.root_recording_id.to_s)
    end

    def messages_plain_conversation?(group_recording, inbox: nil)
      inbox == :my_messages && !messages_can_view_workspace?(group_recording)
    end

    def messages_inbox_href(group_recording, inbox: nil)
      return my_messages_href(group_recording) if inbox == :my_messages

      if respond_to?(:message_group_path)
        message_group_path(group_recording)
      else
        recording_studio_messages.message_group_path(group_recording)
      end
    end

    def my_messages_href(group_recording)
      if respond_to?(:my_message_path)
        my_message_path(group_recording)
      else
        recording_studio_messages.my_message_path(group_recording)
      end
    end

    def messages_inbox_mount_name(group_recording, page: nil)
      parent = page.parent_for(group_recording) if page.respond_to?(:parent_for)
      messages_inbox_title(parent || group_recording&.parent_recording)
    end

    def messages_inbox_avatar_items(group_recording, page: nil, unread: false)
      inbox_granted_actors(group_recording, page).filter_map.with_index do |actor, index|
        item = { name: message_sender_name(actor) }
        item[:status] = :busy if unread && index.zero?
        item
      end
    end

    def inbox_page_for(group_recordings, actor: nil)
      return @inbox_page if actor.nil? && defined?(@inbox_page) && @inbox_page

      RecordingStudioMessages::Services::InboxPage.new(group_recordings, actor: actor || inbox_actor)
    end

    def inbox_actor
      return current_messages_actor if respond_to?(:current_messages_actor, true)
      return Current.actor if defined?(Current) && Current.respond_to?(:actor)

      nil
    end

    def inbox_unread?(group_recording, page)
      page&.unread?(group_recording)
    end

    def inbox_latest_message(group_recording, page)
      return page.latest_for(group_recording) if page

      RecordingStudioMessages.message_recordings(group_recording).last
    end

    def inbox_latest_preview(group_recording, latest, page)
      return page.preview_for(group_recording) if page.respond_to?(:preview_for)

      latest&.recordable&.body
    end

    def inbox_granted_actors(group_recording, page)
      return page.actors_for(group_recording) if page

      RecordingStudioMessages.granted_actors(group_recording)
    end

    def viewable_root_ids
      return unless instance_variable_defined?(:@viewable_root_ids)

      @viewable_root_ids
    end
  end
end
