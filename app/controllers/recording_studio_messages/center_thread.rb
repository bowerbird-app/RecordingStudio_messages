# frozen_string_literal: true

module RecordingStudioMessages
  module CenterThread
    private

    def assign_pane(page, inbox:)
      @group_recordings = Array(page)
      @group_recording = selected_thread_for_pane || first_ready_group_in(@group_recordings, inbox: inbox)
      prepend_selected_thread
      return if @group_recording.blank?
      return unless pane_group_authorized?

      @message_recordings = RecordingStudioMessages.message_recordings(@group_recording)
    end

    def selected_thread_for_pane
      recording = RecordingStudio::Recording.find_by(id: params[MessageCenterHelper::THREAD_PARAM])
      return unless recording&.recordable_type == MESSAGE_GROUP_TYPE
      return unless thread_in_selected_center?(recording) && pane_group_authorized?(recording)

      recording
    end

    def thread_in_selected_center?(recording)
      if @selected_row&.key == Services::MessageCenters::MINE_KEY
        RecordingStudioMessages.my_group_recordings(actor: current_messages_actor).exists?(id: recording.id)
      else
        @mount_recording.present? && recording.parent_recording_id == @mount_recording.id
      end
    end

    def prepend_selected_thread
      return if @group_recording.blank?
      return if @group_recordings.any? { |group| group.id.to_s == @group_recording.id.to_s }

      @group_recordings = [@group_recording] + @group_recordings
    end

    def pane_group_authorized?(recording = @group_recording)
      RecordingStudioAccessible.authorized?(
        actor: current_messages_actor,
        recording: recording,
        role: :view
      )
    end
  end
end
