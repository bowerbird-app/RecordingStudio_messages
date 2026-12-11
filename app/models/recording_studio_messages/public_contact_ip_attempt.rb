# frozen_string_literal: true

require "openssl"
require "zlib"

module RecordingStudioMessages
  # One guest public-contact start from a client address.
  # Counts the same way PublicContactSend does: one row per start, inside a
  # window, under an advisory lock. The address is an HMAC digest. The raw IP is never stored.
  class PublicContactIpAttempt < ApplicationRecord
    self.table_name = "recording_studio_messages_public_contact_ip_attempts"

    LOCK_NAMESPACE = 481_517
    KEY_SALT = "recording_studio_messages.public_contact_ip"

    validates :ip_digest, presence: true

    before_create { self.created_at ||= Time.current }

    def self.claim!(ip)
      digest = digest_for(ip)
      transaction do
        lock_digest!(digest)
        if attempts_used(digest) >= rate_limit
          raise PublicContactIpLimited, Copy.t("errors.public_contact_ip_rate_limited")
        end

        create!(ip_digest: digest)
      end
    end

    def self.digest_for(ip)
      OpenSSL::HMAC.hexdigest("SHA256", signing_key, ip.to_s)
    end

    def self.attempts_used(digest)
      where(ip_digest: digest).where("created_at > ?", window_start).count
    end

    def self.signing_key
      Rails.application.key_generator.generate_key(KEY_SALT, 32)
    end

    def self.lock_digest!(digest)
      key = Zlib.crc32(digest) & 0x7fffffff
      connection.execute(
        "SELECT pg_advisory_xact_lock(#{connection.quote(LOCK_NAMESPACE)}, #{connection.quote(key)})"
      )
    end

    def self.rate_limit
      RecordingStudioMessages.configuration.public_contact_ip_rate_limit
    end

    def self.window_start
      RecordingStudioMessages.configuration.public_contact_ip_rate_window.ago
    end

    private_class_method :digest_for, :attempts_used, :signing_key, :lock_digest!, :rate_limit, :window_start
  end
end
