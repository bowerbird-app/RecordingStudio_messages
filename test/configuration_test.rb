# frozen_string_literal: true

require "test_helper"

class ConfigurationTest < Minitest::Test
  def setup
    @configuration = RecordingStudioMessages::Configuration.new
  end

  def test_merge_updates_known_attributes
    @configuration.merge!(
      api_key: "abc123", timeout: 9, enable_feature_x: true, read_receipts: true, time_break_after: 20
    )

    assert_equal "abc123", @configuration.api_key
    assert_equal 9, @configuration.timeout
    assert_equal true, @configuration.enable_feature_x
    assert_equal true, @configuration.read_receipts
    assert_equal 20.minutes, @configuration.time_break_after
  end

  def test_time_break_after_accepts_a_duration
    @configuration.time_break_after = 8.minutes

    assert_equal 8.minutes, @configuration.time_break_after
  end

  def test_merge_ignores_unknown_keys
    @configuration.merge!(unknown_key: "ignored", timeout: 7)

    refute_respond_to @configuration, :unknown_key
    assert_equal 7, @configuration.timeout
  end

  def test_merge_with_non_enumerable_is_noop
    original = @configuration.to_h

    @configuration.merge!(nil)

    assert_nil @configuration.api_key if original[:api_key].nil?
    assert_equal original[:api_key], @configuration.api_key unless original[:api_key].nil?
    assert_equal original[:timeout], @configuration.timeout
    assert_equal original[:enable_feature_x], @configuration.enable_feature_x
  end

  def test_initialize_uses_environment_api_key_and_defaults
    previous_value = ENV.fetch("RECORDING_STUDIO_MESSAGES_API_KEY", nil)
    ENV["RECORDING_STUDIO_MESSAGES_API_KEY"] = "env-token"

    configuration = RecordingStudioMessages::Configuration.new

    assert_equal "env-token", configuration.api_key
    assert_equal false, configuration.enable_feature_x
    assert_equal 5, configuration.timeout
    assert_nil configuration.admin_notification_root
    assert_nil configuration.resolved_admin_notification_root
    assert_equal "rocket-launch", configuration.public_contact_sent_icon
    assert_equal false, configuration.public_contact_sign_in_after_verification
    assert_nil configuration.public_contact_success_redirect_url
    assert_nil configuration.public_contact_success_redirect_label
    assert_equal false, configuration.read_receipts
    assert_equal 15.minutes, configuration.time_break_after
    assert_equal 5, configuration.public_contact_rate_limit
    assert_equal 1.hour, configuration.public_contact_rate_window
    assert_equal 3, configuration.public_contact_ip_rate_limit
    assert_equal 1.hour, configuration.public_contact_ip_rate_window
    assert_nil configuration.layout
    assert_instance_of RecordingStudio::Hooks, configuration.hooks
  ensure
    ENV["RECORDING_STUDIO_MESSAGES_API_KEY"] = previous_value
  end

  def test_merge_accepts_string_keys
    @configuration.merge!("api_key" => "string-key", "timeout" => 12)

    assert_equal "string-key", @configuration.api_key
    assert_equal 12, @configuration.timeout
  end

  def test_to_h_reports_registered_hook_counts
    @configuration.hooks.before_initialize { nil }
    @configuration.hooks.before_initialize { nil }
    @configuration.hooks.after_service { nil }

    result = @configuration.to_h

    assert_equal 2, result.fetch(:hooks_registered).fetch(:before_initialize)
    assert_equal 1, result.fetch(:hooks_registered).fetch(:after_service)
  end

  def test_resolved_admin_notification_root_calls_a_callable_and_ignores_non_recordings
    @configuration.admin_notification_root = -> {}
    assert_nil @configuration.resolved_admin_notification_root

    @configuration.admin_notification_root = "not-a-recording"
    assert_nil @configuration.resolved_admin_notification_root
  end

  def test_configure_without_block_is_safe
    RecordingStudioMessages.configure

    assert_kind_of RecordingStudioMessages::Configuration, RecordingStudioMessages.configuration
  end

  def test_layout_defaults_to_nil_and_rejects_invalid_values
    assert_nil @configuration.layout

    @configuration.layout = false
    assert_equal false, @configuration.layout

    @configuration.layout = "admin"
    assert_equal "admin", @configuration.layout

    callable = ->(controller:) { controller }
    @configuration.layout = callable
    assert_equal callable, @configuration.layout

    assert_raises(ArgumentError) { @configuration.layout = "  " }
    assert_equal callable, @configuration.layout
    assert_raises(ArgumentError) { @configuration.layout = ->(controller) { controller } }
    assert_equal callable, @configuration.layout
    assert_raises(ArgumentError) { @configuration.layout = 1 }
    assert_equal callable, @configuration.layout

    @configuration.layout = ->(controller:) { controller && 1 }
    assert_raises(ArgumentError) do
      RecordingStudio::Layout.resolve(@configuration.layout, controller: Object.new)
    end
  end

  def test_nil_layout_falls_through_to_the_core_layout_then_the_default_name
    controller = Object.new
    assert_nil RecordingStudio::Layout.resolve(nil, controller: controller)
    assert_equal "recording_studio/default_layout", RecordingStudio::DEFAULT_LAYOUT
    assert_equal false, RecordingStudio::Layout.resolve(false, controller: controller)

    seen = nil
    callable = lambda do |controller:|
      seen = controller
      "pages"
    end
    resolved = RecordingStudio::Layout.resolve(callable, controller: controller)
    assert_equal controller, seen
    assert_equal "pages", resolved
  end

  def test_public_contact_ip_rate_settings_validate_like_the_mount_rate_settings
    assert_equal 3, @configuration.public_contact_ip_rate_limit
    assert_equal 1.hour, @configuration.public_contact_ip_rate_window

    @configuration.public_contact_rate_limit = nil
    @configuration.public_contact_ip_rate_limit = nil
    assert_equal 5, @configuration.public_contact_rate_limit
    assert_equal 3, @configuration.public_contact_ip_rate_limit

    @configuration.public_contact_rate_limit = ""
    @configuration.public_contact_ip_rate_limit = ""
    assert_equal 5, @configuration.public_contact_rate_limit
    assert_equal 3, @configuration.public_contact_ip_rate_limit

    @configuration.public_contact_rate_limit = "4"
    @configuration.public_contact_ip_rate_limit = "4"
    assert_equal 4, @configuration.public_contact_rate_limit
    assert_equal 4, @configuration.public_contact_ip_rate_limit

    @configuration.public_contact_rate_limit = 6
    @configuration.public_contact_ip_rate_limit = 6
    assert_equal 6, @configuration.public_contact_rate_limit
    assert_equal 6, @configuration.public_contact_ip_rate_limit

    assert_raises(ArgumentError) { @configuration.public_contact_rate_limit = "nope" }
    assert_raises(ArgumentError) { @configuration.public_contact_ip_rate_limit = "nope" }
    assert_equal 6, @configuration.public_contact_rate_limit
    assert_equal 6, @configuration.public_contact_ip_rate_limit

    [nil, "", 45.minutes, "90", "abc"].each do |value|
      @configuration.public_contact_rate_window = value
      @configuration.public_contact_ip_rate_window = value
      assert_equal @configuration.public_contact_rate_window, @configuration.public_contact_ip_rate_window
    end
    assert_equal 0.seconds, @configuration.public_contact_ip_rate_window

    @configuration.merge!(public_contact_ip_rate_limit: 2, public_contact_ip_rate_window: 10.minutes)
    assert_equal 2, @configuration.public_contact_ip_rate_limit
    assert_equal 10.minutes, @configuration.public_contact_ip_rate_window
  end

  def test_engine_controllers_do_not_hardcode_a_recording_studio_layout
    assert_empty RecordingStudio::Layout.hardcoded_layout_paths(RecordingStudioMessages::Engine.root)
  end
end
