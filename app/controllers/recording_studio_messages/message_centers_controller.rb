# frozen_string_literal: true

module RecordingStudioMessages
  class MessageCentersController < ApplicationController
    PAGE_SIZE = 50

    def index
      if current_messages_actor.blank?
        redirect_to main_app.root_path
        return
      end

      @rows = helpers.message_center_rows
      @selected_row = selected_center_row
      load_selected_pane
    end

    private

    def selected_center_row
      return if @rows.blank?

      requested = params[MessageCenterHelper::CENTER_PARAM].to_s
      @rows.find { |row| row.key == requested } ||
        @rows.find { |row| row.key == Services::MessageCenters::MINE_KEY } ||
        @rows.first
    end

    def load_selected_pane
      return if @selected_row.blank?

      @unread_filter = unread_filter?
      if @selected_row.key == Services::MessageCenters::MINE_KEY
        load_my_messages_pane
      else
        load_mount_pane
      end
    end

    def load_my_messages_pane
      @inbox = :my_messages
      @mount_recording = nil
      @viewable_root_ids = Services::ViewableRoots.ids_for(current_messages_actor)
      page = RecordingStudioMessages.my_group_recordings(
        actor: current_messages_actor,
        limit: PAGE_SIZE,
        unread: @unread_filter
      ).to_a
      assign_pane(page, inbox: :my_messages)
    end

    def load_mount_pane
      @inbox = nil
      @mount_recording = mount_for_selected_center
      return if @mount_recording.blank?

      page = RecordingStudioMessages.viewable_group_recordings(
        actor: current_messages_actor,
        mount_recording: @mount_recording,
        unread: @unread_filter,
        limit: PAGE_SIZE
      )
      assign_pane(page, inbox: nil)
    end

    def assign_pane(page, inbox:)
      @older_href = older_href_for(page)
      @group_recordings = page
      @group_recording = first_ready_group(page, inbox: inbox)
      return if @group_recording.blank?
      return unless pane_group_authorized?

      @message_recordings = RecordingStudioMessages.message_recordings(@group_recording)
    end

    def pane_group_authorized?
      RecordingStudioAccessible.authorized?(
        actor: current_messages_actor,
        recording: @group_recording,
        role: :view
      )
    end

    def first_ready_group(page, inbox:)
      if inbox == :my_messages
        inbox_page = Services::InboxPage.new(page, actor: current_messages_actor)
        page.find { |group| inbox_page.ready?(group) }
      else
        page.find { |group| RecordingStudioMessages.latest_message_recording(group).present? }
      end
    end

    def older_href_for(page)
      return if page.length < PAGE_SIZE

      query = { after_id: page.last.id }
      query[:unread] = 1 if @unread_filter
      query[MessageCenterHelper::CENTER_PARAM] = @selected_row&.key
      message_centers_path(query.compact)
    end

    def mount_for_selected_center
      key = @selected_row&.key.to_s
      return if key.blank?

      Services::MessageCenterQuery.new(actor: current_messages_actor, root: nil).visible.find do |mount|
        mount.recordable.key.to_s == key
      end
    end

    def unread_filter?
      ActiveModel::Type::Boolean.new.cast(params[:unread])
    end
  end
end
