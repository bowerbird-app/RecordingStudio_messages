# frozen_string_literal: true

require "zlib"

module RecordingStudioMessages
  # One counted public-contact send. The same intent inserts one row.
  class PublicContactSend < ApplicationRecord
    self.table_name = "recording_studio_messages_public_contact_sends"

    LOCK_NAMESPACE = 481_516

    validates :mount_recording_id, presence: true

    before_create { self.created_at ||= Time.current }

    def self.claim!(mount:, intent: nil)
      raise ArgumentError, "mount is required" if mount.blank?

      require_transaction!
      lock_mount!(mount)
      return if already_counted?(intent)

      insert_send!(mount, intent)
    rescue ActiveRecord::RecordNotUnique
      raise unless already_counted?(intent)
    end

    def self.require_transaction!
      return if connection.transaction_open?

      raise Error, "public contact rate limit must run inside a transaction"
    end

    def self.insert_send!(mount, intent)
      raise Error, Copy.t("errors.public_contact_rate_limited") if sends_used(mount) >= rate_limit

      create!(mount_recording_id: mount.id, public_contact_intent_id: intent&.id)
    end

    def self.sends_used(mount)
      where(mount_recording_id: mount.id).where("created_at > ?", window_start).count
    end

    def self.already_counted?(intent)
      intent.present? && exists?(public_contact_intent_id: intent.id)
    end

    def self.lock_mount!(mount)
      key = Zlib.crc32(mount.id.to_s) & 0x7fffffff
      connection.execute(
        "SELECT pg_advisory_xact_lock(#{connection.quote(LOCK_NAMESPACE)}, #{connection.quote(key)})"
      )
    end

    def self.rate_limit
      RecordingStudioMessages.configuration.public_contact_rate_limit
    end

    def self.window_start
      RecordingStudioMessages.configuration.public_contact_rate_window.ago
    end

    private_class_method :require_transaction!, :insert_send!, :sends_used,
                         :already_counted?, :lock_mount!, :rate_limit, :window_start
  end
end
