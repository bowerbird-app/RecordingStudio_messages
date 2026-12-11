# frozen_string_literal: true

require "net/smtp"

module RecordingStudioMessages
  module PublicContact
    # Net::SMTPError is the mixin those SMTP failures include.
    CODE_DELIVERY_ERRORS = [
      Errno::ECONNREFUSED,
      Net::OpenTimeout,
      Net::ReadTimeout,
      Net::SMTPError
    ].freeze
    # Users records the send limit before the mail goes out. Drop those
    # cache entries when delivery fails so the same email can try again.
    CODE_SEND_LIMIT_PREFIX = "recording_studio_user:otp:rl"
    private_constant :CODE_DELIVERY_ERRORS, :CODE_SEND_LIMIT_PREFIX

    class << self
      private

      def issue_challenge!(email, request, source)
        written_keys = []
        subscriptions = watch_code_send_cache(written_keys)
        RecordingStudioUser.start_otp_challenge!(**challenge_arguments(email, request, source))
      rescue *CODE_DELIVERY_ERRORS => e
        release_code_send_limits(written_keys)
        report_code_delivery_failure(e)
        raise Error, Copy.t("errors.send_code")
      ensure
        Array(subscriptions).each { |subscription| ActiveSupport::Notifications.unsubscribe(subscription) }
      end

      def watch_code_send_cache(written_keys)
        home = Thread.current
        callback = lambda do |event|
          next unless Thread.current.equal?(home)

          remember_cache_key(written_keys, event.payload[:key])
        end
        %w[cache_increment.active_support cache_write.active_support].map do |name|
          ActiveSupport::Notifications.subscribe(name, callback)
        end
      end

      def remember_cache_key(written_keys, key)
        return unless key.is_a?(String) && key.include?(CODE_SEND_LIMIT_PREFIX)

        written_keys << key
      end

      def release_code_send_limits(keys)
        keys.uniq.each do |key|
          Rails.cache.delete(key)
          Rails.cache.delete(key, namespace: nil)
        end
      end

      def report_code_delivery_failure(exception)
        Rails.error.report(exception, handled: true)
      end
    end
  end
end
