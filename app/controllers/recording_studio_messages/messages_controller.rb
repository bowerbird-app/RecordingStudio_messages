# frozen_string_literal: true

module RecordingStudioMessages
  class MessagesController < ApplicationController
    rescue_from RecordingStudioMessages::NotAuthorized, with: :handle_not_authorized
    rescue_from RecordingStudioMessages::Error, with: :handle_send_error

    def create
      @group_recording = find_group_recording
      authorize_group!(:edit)
      @client_token = message_params[:client_token].to_s.strip.presence
      @message_recording = send_current_message
      prepare_send_response
      respond_after_send
    end

    private

    def send_current_message
      RecordingStudioMessages.send_message(
        group_recording: @group_recording,
        body: message_params[:body],
        actor: current_messages_actor,
        files: uploaded_files,
        url: panel_url,
        references: submitted_references,
        client_token: @client_token
      )
    end

    def prepare_send_response
      scope = RecordingStudioMessages.message_recordings(@group_recording)
      if @client_token.blank?
        @message_recordings = scope
        return
      end

      @previous_recording = scope.where.not(id: @message_recording.id).reorder(created_at: :desc, id: :desc).first
    end

    def respond_after_send
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to after_send_path, notice: Copy.t("flashes.sent") }
      end
    end

    def message_params
      params.fetch(:message, {}).permit(:body, :client_token, files: [], references: %i[recording_id title url])
    end

    def uploaded_files
      Array(message_params[:files]).compact_blank
    end

    def submitted_references
      raw = params.dig(:message, :references)
      return [] if raw.blank?

      items = raw.is_a?(Array) ? raw : raw.to_unsafe_h.values
      items.filter_map do |item|
        next if item.blank?

        permitted = item.respond_to?(:permit) ? item.permit(:recording_id, :title, :url) : item
        permitted.to_h.symbolize_keys
      end
    end

    def panel_url
      return_to_path.presence || message_group_path(@group_recording)
    end

    def after_send_path
      return_to_path.presence || message_group_path(@group_recording)
    end

    def return_to_path
      candidate = params[:return_to].to_s
      return if candidate.blank?
      return unless candidate.start_with?("/")
      return if candidate.start_with?("//", "/\\")

      candidate
    end

    def handle_send_error(exception)
      # NotAuthorized is an Error, and rescue_from matches it here.
      # A denial still redirects so the existing alert shows. A content
      # error on a turbo stream only fills the composer error and leaves the draft.
      if exception.is_a?(RecordingStudioMessages::NotAuthorized)
        redirect_back_or_to(panel_url, alert: exception.message)
        return
      end

      @send_error = exception.message
      respond_to do |format|
        format.turbo_stream { render "send_error", status: :unprocessable_entity }
        format.html { redirect_back_or_to(panel_url, alert: exception.message) }
      end
    end
  end
end
