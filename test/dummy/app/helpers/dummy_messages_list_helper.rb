# frozen_string_literal: true

module DummyMessagesListHelper
  def messages_list_header_title(mount:, actor:)
    return unless actor

    return messages_t("inbox.my_title") if mount.nil?

    case mount.recordable&.key.to_s
    when DummyCatalog::SUPPORT_KEY
      I18n.t("dummy.home.staff_message_center")
    when DummyCatalog::INBOX_KEY
      I18n.t("dummy.home.inbox")
    else
      messages_inbox_title(mount)
    end
  end
end
