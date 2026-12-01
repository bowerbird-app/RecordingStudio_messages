# frozen_string_literal: true

module RecordingStudioMessages
  class MessageCentersController < ApplicationController
    def index
      if current_messages_actor.blank?
        redirect_to main_app.root_path
        return
      end

      @rows = helpers.message_center_rows
    end
  end
end
