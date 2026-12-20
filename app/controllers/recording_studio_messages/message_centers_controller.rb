# frozen_string_literal: true

module RecordingStudioMessages
  class MessageCentersController < ApplicationController
    def index
      if current_messages_actor.blank?
        redirect_to main_app.root_path
        return
      end

      @rows = helpers.message_center_rows(root: params[:root_id].presence)
      return unless picker_frame_request?

      render partial: "recording_studio_messages/message_centers/picker_frame",
             locals: { rows: @rows },
             layout: false
    end

    private

    def picker_frame_request?
      turbo_frame_request? &&
        turbo_frame_request_id == MessageCenterHelper::PICKER_FRAME_ID
    end
  end
end
