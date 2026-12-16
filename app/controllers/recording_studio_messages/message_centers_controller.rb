# frozen_string_literal: true

module RecordingStudioMessages
  class MessageCentersController < ApplicationController
    include InboxList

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
      @rows.find { |row| row.key.to_s == requested } ||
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
        after: after_recording,
        limit: InboxList::PAGE_SIZE,
        unread: @unread_filter
      ).to_a
      assign_pane(page, inbox: :my_messages)
    end

    def load_mount_pane
      @inbox = nil
      @mount_recording = mount_for_selected_center
      return if @mount_recording.blank?

      assign_pane(mount_inbox_page, inbox: nil)
    end

    def mount_inbox_page
      RecordingStudioMessages.viewable_group_recordings(
        actor: current_messages_actor,
        mount_recording: @mount_recording,
        unread: @unread_filter,
        after: after_recording,
        limit: InboxList::PAGE_SIZE
      )
    end

    def assign_pane(page, inbox:)
      @group_recordings = page
      @group_recording = first_ready_group_in(page, inbox: inbox)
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

    def mount_for_selected_center
      id = @selected_row&.key.to_s
      return if id.blank? || id == Services::MessageCenters::MINE_KEY

      Services::MessageCenterQuery.new(actor: current_messages_actor, root: nil).visible.find do |mount|
        mount.id.to_s == id
      end
    end

    def keep_after_recording?(recording)
      return false unless after_group?(recording)

      @inbox == :my_messages ? mine_after?(recording) : mount_after?(recording)
    end

    def after_group?(recording)
      recording.present? && recording.recordable_type == MESSAGE_GROUP_TYPE
    end

    def mine_after?(recording)
      RecordingStudioMessages.my_group_recordings(actor: current_messages_actor).exists?(id: recording.id)
    end

    def mount_after?(recording)
      return false if @mount_recording.blank? || recording.parent_recording_id != @mount_recording.id

      RecordingStudioAccessible.authorized?(
        actor: current_messages_actor,
        recording: recording,
        role: :view
      )
    end
  end
end
