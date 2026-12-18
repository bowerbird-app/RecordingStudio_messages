# frozen_string_literal: true

module RecordingStudioMessages
  module PanelHelper
    include CopyHelper

    def messages_message_center_panel_id
      "messages-message-center-panel"
    end

    def messages_panel_form_url(group_recording)
      if respond_to?(:message_group_messages_path)
        message_group_messages_path(group_recording)
      else
        recording_studio_messages.message_group_messages_path(group_recording)
      end
    end

    def messages_group_rename_url(group_recording, inbox: nil)
      path = if respond_to?(:rename_message_group_path)
               rename_message_group_path(group_recording)
             else
               recording_studio_messages.rename_message_group_path(group_recording)
             end
      return path unless inbox == :my_messages

      "#{path}?inbox=my_messages"
    end

    def messages_can_rename_group?(group_recording, actor: nil)
      actor ||= current_messages_actor if respond_to?(:current_messages_actor, true)
      return false if group_recording.blank? || actor.blank?

      RecordingStudioAccessible.authorized?(
        actor: actor,
        recording: group_recording,
        role: :edit
      )
    end

    def messages_group_title(group_recording, actor: nil)
      actor ||= current_messages_actor if respond_to?(:current_messages_actor, true)
      RecordingStudioMessages::GroupTitle.for(group_recording, viewer: actor)
    end

    # Flatpack pins pre-wrap on the inline-edit surface so a contenteditable
    # box matches its rest state. That wrap wins over the header's truncate,
    # so a long name would grow to several lines. This rule keeps the title
    # on one line inside the free width the header already gives it.
    HEADER_TITLE_STYLE = <<~CSS
      [data-flat-pack-chat-panel-part=header] .fp-inline-edit {
        display: block;
        max-width: 100%;
        width: 100%;
      }

      [data-flat-pack-chat-panel-part=header] .fp-inline-edit__surface {
        display: block;
        max-width: 100%;
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
      }
    CSS

    def messages_header_title_style
      tag.style(HEADER_TITLE_STYLE)
    end

    def messages_panel_header_title(group_recording, actor:, inbox: nil)
      title = messages_group_title(group_recording, actor: actor)
      return messages_truncated_title(title) unless messages_can_rename_group?(group_recording, actor: actor)

      render FlatPack::InlineEdit::Component.new(
        **inline_edit_title_arguments(group_recording, title, inbox: inbox)
      )
    end

    def messages_truncated_title(text)
      text = text.to_s
      tag.span(text, class: "block min-w-0 truncate", title: text)
    end

    def inline_edit_title_arguments(group_recording, title, inbox: nil)
      {
        name: "message_group[title]", value: title, tag: :span,
        update_url: messages_group_rename_url(group_recording, inbox: inbox),
        method: :patch, maxlength: RecordingStudioMessages::MessageGroup::TITLE_MAX,
        required: false, save_on_blur: true,
        label: Copy.t("panel.title_label"),
        placeholder: Copy.t("panel.title_placeholder"),
        class: "max-w-full truncate",
        title: title
      }
    end

    def messages_panel_return_to
      request.fullpath
    end

    def messages_thread_face_group(group_recording)
      if messages_thread_manage_faces?(group_recording)
        recording_studio_accessible_avatars(group_recording, button_style: :ghost, scope: :all)
      else
        recording_studio_accessible_viewer_avatars(group_recording, size: :sm, max: 3, overlap: :sm, scope: :all)
      end
    end

    def messages_thread_manage_faces?(group_recording)
      !RecordingStudioMessages.hide_access_for_group?(group_recording) &&
        recording_studio_accessible_manage_access?(group_recording)
    end

    def messages_panel_right_header(group_recording, actor:, mount:)
      return unless group_recording && actor && mount

      nil
    end

    def messages_panel_right_header_mobile(group_recording, actor:, mount:)
      return unless group_recording && actor && mount

      nil
    end

    def messages_panel_after(group_recording, actor:, mount:)
      return unless group_recording && actor && mount

      nil
    end

    def messages_empty_center_state(unread_filter:, inbox: nil, mount_recording: nil, **)
      unread_only = ActiveModel::Type::Boolean.new.cast(unread_filter) == true
      return messages_empty_copy("inbox.empty_unread") if unread_only
      return messages_empty_copy("inbox.empty") if inbox == :my_messages

      thread = messages_empty_thread_copy(nil, mount_recording)
      if RecordingStudioMessages::EmptyThread.spec_for(mount_recording).present?
        return { title: thread.title, description: thread.hint.presence }
      end

      messages_empty_copy("inbox.empty")
    end

    def messages_empty_copy(title_key)
      { title: messages_t(title_key), description: messages_t("inbox.empty_hint") }
    end

    def messages_empty_thread_copy(group_recording, mount_recording)
      if group_recording
        RecordingStudioMessages.empty_thread_copy(group_recording)
      else
        RecordingStudioMessages::EmptyThread.copy_for_mount(mount_recording)
      end
    end

    def messages_panel_list_id(group_recording)
      "conversation-#{group_recording.id}-messages"
    end

    def messages_panel_empty_id(group_recording)
      "conversation-#{group_recording.id}-empty"
    end

    def messages_panel_composer_id(group_recording)
      "conversation-#{group_recording.id}-composer"
    end

    def messages_panel_composer_error_id(group_recording)
      "#{messages_panel_composer_id(group_recording)}-error"
    end

    def message_dom_id(message_recording)
      "message-#{message_recording.id}"
    end

    def pending_message_dom_id(token)
      "pending-#{token}"
    end

    def messages_sending_meta
      rendered = render(FlatPack::Chat::MessageMeta::Component.new(state: :sending, class: "justify-end")).to_s
      label = ERB::Util.html_escape(messages_t("composer.sending"))
      stock = ERB::Util.html_escape(I18n.t("flatpack.chat.sending", default: "Sending..."))
      swapped = rendered.include?(stock) ? rendered.sub(stock, label) : rendered
      swapped.html_safe
    end

    def messages_composer_actions(group_recording, actor:, mount:)
      RecordingStudioMessages.composer_actions_for(group_recording, actor, mount)
    end

    def messages_composer_action_modal_id(action)
      "messages-composer-action-#{action.key}"
    end

    def messages_composer_action_frame_id(action)
      "#{messages_composer_action_modal_id(action)}-frame"
    end

    def linked_message_body(text)
      RecordingStudioMessages.auto_link(text).html_safe
    end

    def message_references_visible(message_recordings, actor:)
      RecordingStudioMessages.visible_message_references(message_recordings, actor: actor)
    end

    def message_reference_title(recording)
      recordable = recording&.recordable
      return Copy.t("composer.linked_item") if recordable.blank?
      return recordable.title if recordable.respond_to?(:title) && recordable.title.present?
      return recordable.name if recordable.respond_to?(:name) && recordable.name.present?

      Copy.t("composer.linked_item")
    end

    def message_reference_href(_recording)
      nil
    end

    def message_embed_partial_for(recording)
      RecordingStudioMessages.message_embed_partial(recording.recordable_type)
    end

    def message_sender_for(message_recording)
      created_event_for(message_recording)&.actor
    end

    def created_event_for(message_recording)
      association = message_recording.association(:events)
      unless association.loaded?
        return association.scope.where(action: "created").order(:occurred_at, :created_at).first
      end

      created = association.target.select { |event| event.action == "created" }
      created.min_by { |event| [event.occurred_at || event.created_at, event.created_at] }
    end

    def message_sender_name(actor)
      RecordingStudioMessages::ActorName.for(actor).presence || Copy.t("panel.someone")
    end

    def outgoing_message?(message_recording, actor:)
      same_message_actor?(message_sender_for(message_recording), actor)
    end

    def same_message_actor?(left, right)
      return false if left.blank? || right.blank?

      left.instance_of?(right.class) && left.id.to_s == right.id.to_s
    end

    def message_timestamp(message_recording)
      message_recording.created_at
    end

    def message_clock(message_recording)
      format_message_clock(message_timestamp(message_recording))
    end

    def format_message_clock(time)
      return time.to_s unless time.respond_to?(:strftime)

      time.strftime("%l:%M %p").strip
    end

    def message_day_break?(previous, current)
      previous.blank? || message_timestamp(previous).to_date != message_timestamp(current).to_date
    end

    def message_time_break?(previous, current)
      return false if previous.blank? || message_day_break?(previous, current)

      previous_at = message_timestamp(previous)
      current_at = message_timestamp(current)
      return false if previous_at.blank? || current_at.blank?

      (current_at - previous_at) > RecordingStudioMessages.configuration.time_break_after
    end

    def message_seen_by(group_recording, viewer:, latest_message: nil)
      RecordingStudioMessages.seen_by(
        group_recording: group_recording,
        viewer: viewer,
        latest_message: latest_message
      )
    end

    def message_receipt_readers(actors, message_recording:)
      Array(actors).reject { |actor| same_message_actor?(actor, message_sender_for(message_recording)) }
    end

    def message_seen_label(actors)
      people = Array(actors)
      names = people.map { |actor| message_sender_name(actor) }.to_sentence
      Copy.t("panel.seen_by", count: people.size, names: names)
    end

    def message_day_label(date)
      Copy.l(date, format: "%-d %b %Y")
    end

    def message_attachments_by_parent(message_recordings)
      ids = Array(message_recordings).filter_map { |recording| recording.id if recording.respond_to?(:id) }
      return {} if ids.empty?

      message_attachment_rows(ids).each_with_object({}) do |row, grouped|
        grouped[row.parent_recording_id] ||= []
        grouped[row.parent_recording_id] << row
      end
    rescue StandardError => e
      log_message_attachments_error(e)
      {}
    end

    def message_attachments_for(message_recording)
      return [] unless message_recording.respond_to?(:attachments)

      records = message_recording.attachments
      return records.to_a if records.respond_to?(:to_a)

      Array(records)
    rescue StandardError => e
      log_message_attachments_error(e)
      []
    end

    def message_attachment_rows(parent_ids)
      RecordingStudio::Recording.unscoped.kept.where(
        recordable_type: "RecordingStudioAttachable::Attachment",
        parent_recording_id: parent_ids
      ).includes(recordable: { file_attachment: :blob }).order(created_at: :desc, id: :desc)
    end

    def log_message_attachments_error(error)
      return unless defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger

      Rails.logger.error(
        "[RecordingStudioMessages] message attachments failed: #{error.class}: #{error.message}"
      )
    end

    def message_attachment_href(attachment_recording)
      return unless attachment_recording

      if respond_to?(:recording_studio_attachable) &&
         recording_studio_attachable.respond_to?(:attachment_file_path)
        return recording_studio_attachable.attachment_file_path(attachment_recording)
      end

      blob = attachment_recording.recordable&.file
      return unless blob.respond_to?(:signed_id)

      rails_blob_path(blob, only_path: true)
    rescue StandardError
      nil
    end

    def message_attachment_thumbnail(attachment_recording)
      attachment = attachment_recording&.recordable
      return unless attachment.respond_to?(:attachment_kind)
      return unless attachment.attachment_kind.to_s == "image"

      message_attachment_href(attachment_recording)
    end
  end
end
