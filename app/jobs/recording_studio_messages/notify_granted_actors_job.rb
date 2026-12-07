# frozen_string_literal: true

module RecordingStudioMessages
  class NotifyGrantedActorsJob < ActiveJob::Base
    LOCATE_ERRORS = [
      ActiveRecord::RecordNotFound,
      GlobalID::Locator::Error,
      GlobalID::Locator::InvalidModelIdError
    ].freeze

    def self.enqueue_after_commit(notice)
      RecordingStudioMessages::Message.connection.current_transaction.after_commit { enqueue(notice) }
    end

    def self.enqueue(notice)
      perform_later(**arguments_for(notice))
    rescue ActiveJob::EnqueueError => e
      return unless defined?(Rails) && Rails.logger

      Rails.logger.error("[RecordingStudioMessages] notify job enqueue failed: #{e.class}: #{e.message}")
    end

    def self.arguments_for(notice)
      {
        group_recording_id: notice[:group_recording].id,
        message_recording_id: notice[:message_recording].id,
        actor_gid: notice[:actor].to_global_id.to_s,
        body: notice[:body],
        url: notice[:url],
        notification_type: notice[:notification_type]&.to_s,
        recipient_gids: gid_list(notice[:recipients])
      }
    end

    def self.gid_list(recipients)
      return if recipients.nil?

      Array.wrap(recipients).compact.map { |recipient| recipient.to_global_id.to_s }
    end

    def perform(group_recording_id:, message_recording_id:, actor_gid:, body:, url:, notification_type:,
                recipient_gids:)
      notify(**load_notice(group_recording_id, message_recording_id, actor_gid, recipient_gids),
             body: body, url: url, notification_type: notification_type.presence&.to_sym)
    end

    private

    def notify(group_recording:, message_recording:, actor:, recipients:, **notice)
      return if group_recording.blank? || message_recording.blank? || actor.blank?

      Services::NotifyGrantedActors.call(
        group_recording: group_recording,
        message_recording: message_recording,
        actor: actor,
        recipients: recipients,
        **notice
      )
    end

    def load_notice(group_recording_id, message_recording_id, actor_gid, recipient_gids)
      {
        group_recording: locate_recording(group_recording_id),
        message_recording: locate_recording(message_recording_id),
        actor: locate_gid(actor_gid),
        recipients: load_recipients(recipient_gids)
      }
    end

    def locate_recording(id)
      RecordingStudio::Recording.unscoped.kept.find_by(id: id)
    end

    def locate_gid(gid)
      return if gid.blank?

      GlobalID::Locator.locate(gid)
    rescue *LOCATE_ERRORS
      nil
    end

    def load_recipients(recipient_gids)
      return if recipient_gids.nil?

      Array.wrap(recipient_gids).filter_map { |gid| locate_gid(gid) }
    end
  end
end
