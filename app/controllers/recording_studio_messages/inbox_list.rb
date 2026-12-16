# frozen_string_literal: true

module RecordingStudioMessages
  module InboxList
    extend ActiveSupport::Concern

    PAGE_SIZE = 50

    private

    def unread_filter?
      ActiveModel::Type::Boolean.new.cast(params[:unread])
    end

    def after_recording
      raw = params[:after_id].presence
      return if raw.blank?

      recording = RecordingStudio::Recording.find_by(id: raw)
      return unless keep_after_recording?(recording)

      recording
    rescue ActiveRecord::StatementInvalid
      nil
    end

    def first_ready_group_in(page, inbox: nil)
      records = Array(page)
      if inbox == :my_messages
        ready = Services::InboxPage.new(records, actor: current_messages_actor)
        records.find { |group| ready.ready?(group) }
      else
        records.find { |group| RecordingStudioMessages.latest_message_recording(group).present? }
      end
    end
  end
end
