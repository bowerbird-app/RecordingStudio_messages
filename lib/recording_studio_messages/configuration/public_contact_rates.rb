# frozen_string_literal: true

module RecordingStudioMessages
  # Count and window settings for public contact. Blank values restore the default.
  # A count that is not an integer raises ArgumentError. A window is a duration, or a number of seconds.
  module PublicContactRates
    def public_contact_rate_limit
      setting(:@public_contact_rate_limit, Configuration::DEFAULT_PUBLIC_CONTACT_RATE_LIMIT)
    end

    def public_contact_rate_limit=(value)
      @public_contact_rate_limit = coerce_count(value, Configuration::DEFAULT_PUBLIC_CONTACT_RATE_LIMIT)
    end

    def public_contact_rate_window
      setting(:@public_contact_rate_window, Configuration::DEFAULT_PUBLIC_CONTACT_RATE_WINDOW)
    end

    def public_contact_rate_window=(value)
      @public_contact_rate_window = coerce_rate_window(value, Configuration::DEFAULT_PUBLIC_CONTACT_RATE_WINDOW)
    end

    def public_contact_ip_rate_limit
      setting(:@public_contact_ip_rate_limit, Configuration::DEFAULT_PUBLIC_CONTACT_IP_RATE_LIMIT)
    end

    def public_contact_ip_rate_limit=(value)
      @public_contact_ip_rate_limit = coerce_count(value, Configuration::DEFAULT_PUBLIC_CONTACT_IP_RATE_LIMIT)
    end

    def public_contact_ip_rate_window
      setting(:@public_contact_ip_rate_window, Configuration::DEFAULT_PUBLIC_CONTACT_IP_RATE_WINDOW)
    end

    def public_contact_ip_rate_window=(value)
      @public_contact_ip_rate_window = coerce_rate_window(value, Configuration::DEFAULT_PUBLIC_CONTACT_IP_RATE_WINDOW)
    end

    private

    def setting(ivar, default)
      value = instance_variable_get(ivar)
      value.nil? ? default : value
    end

    def coerce_count(value, default)
      return default if value.blank?

      Integer(value)
    end

    def coerce_rate_window(value, default)
      return default if value.blank?
      return value if value.is_a?(ActiveSupport::Duration)

      value.to_i.seconds
    end
  end
end
