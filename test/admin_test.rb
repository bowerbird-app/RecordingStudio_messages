# frozen_string_literal: true

require "test_helper"
require "recording_studio_admin"

class AdminTest < Minitest::Test
  def setup
    RecordingStudioMessages::Admin.register!
  end

  def test_register_skips_when_admin_is_missing
    admin = RecordingStudioAdmin
    Object.send(:remove_const, :RecordingStudioAdmin)

    assert_nil RecordingStudioMessages::Admin.register!
  ensure
    Object.const_set(:RecordingStudioAdmin, admin) unless defined?(RecordingStudioAdmin)
  end

  def test_register_adds_the_section_screens_and_widgets
    assert_equal RecordingStudioMessages::Admin::Section, RecordingStudioAdmin.section_for("message_centers")
    assert_equal RecordingStudioMessages::Admin::MessageCentersScreen,
                 RecordingStudioAdmin.screen_for("message_centers")
    assert_equal RecordingStudioMessages::Admin::ConversationsScreen, RecordingStudioAdmin.screen_for("conversations")
    assert_equal RecordingStudioMessages::Admin::ContactRequestsScreen,
                 RecordingStudioAdmin.screen_for("contact_requests")
    assert RecordingStudioAdmin.widget_for("widgets.message_centers.messages_sent")
    assert RecordingStudioAdmin.widget_for("widgets.message_centers.conversations_started")
    assert RecordingStudioAdmin.widget_for("widgets.message_centers.contact_requests")
    assert RecordingStudioAdmin.widget_for("widgets.message_centers.contact_status")
  end

  def test_engine_prepares_admin
    names = RecordingStudioMessages::Engine.initializers.map(&:name)

    assert_includes names, "recording_studio_messages.admin"
  end

  def test_section_is_site_wide
    section = RecordingStudioMessages::Admin::Section

    assert_equal "message_centers", section.key
    assert_equal "Message centers", section.title
    assert_equal :site, section.blast_radius
    assert_equal(%w[message_centers conversations contact_requests], section.links.map { |link| link.name.to_s })
    assert_equal [
      "widgets.message_centers.messages_sent",
      "widgets.message_centers.conversations_started",
      "widgets.message_centers.contact_requests",
      "widgets.message_centers.contact_status"
    ], section.widget_keys
  end

  def test_message_center_columns_and_filters
    screen = RecordingStudioMessages::Admin::MessageCentersScreen
    table = screen.table

    assert_equal "message_centers", screen.key
    assert_equal :site, screen.blast_radius
    assert_equal(%w[parent_type center_key access public_contact], screen.filters.map { |filter| filter.key.to_s })
    assert_equal(%w[parent key access public_contact membership conversation_count],
                 table.columns.map { |column| column.key.to_s })
    assert_equal(%w[key], table.columns.select(&:sortable).map { |column| column.key.to_s })
    assert_empty table.actions
    assert_empty table.filters
    assert_equal 25, table.pagination_options[:per_page]
    assert_equal :key, table.default_sort_key
    assert_equal "asc", table.default_direction
    refute_includes table.columns.map { |column| column.key.to_s }, "body"
  end

  def test_conversation_columns_and_filters
    screen = RecordingStudioMessages::Admin::ConversationsScreen
    table = screen.table

    assert_equal "Message text is not shown here.", screen.subtitle
    assert_equal :site, screen.blast_radius
    assert_equal(%w[date_range message_center], screen.filters.map { |filter| filter.key.to_s })
    assert_equal :last_message_at, screen.filters.first.options[:field]
    assert_equal(%w[search], table.filters.map { |filter| filter.key.to_s })
    assert_equal(%w[title message_center last_message_at message_count people_count tag_list], column_keys(table))
    assert_equal(%w[title last_message_at], sortable_keys(table))
    assert_equal 25, table.pagination_options[:per_page]
    assert_equal :last_message_at, table.default_sort_key
    assert_equal "desc", table.default_direction
    refute_includes column_keys(table), "body"
  end

  def test_conversation_open_action_is_a_get_link
    action = RecordingStudioMessages::Admin::ConversationsScreen.table.actions.first

    assert_equal [:open], RecordingStudioMessages::Admin::ConversationsScreen.table.actions.map(&:name)
    assert_equal "Open", action.text
    assert_nil action.method
  end

  def test_contact_request_columns
    screen = RecordingStudioMessages::Admin::ContactRequestsScreen
    table = screen.table

    assert_equal "contact_requests", screen.key
    assert_equal :site, screen.blast_radius
    assert_empty screen.filters
    assert_equal(%w[submitted_name email message_center status created_at expires_at],
                 table.columns.map { |column| column.key.to_s })
    assert_equal(%w[submitted_name email created_at expires_at],
                 table.columns.select(&:sortable).map { |column| column.key.to_s })
    assert_empty table.actions
    assert_equal 25, table.pagination_options[:per_page]
    assert_equal :created_at, table.default_sort_key
    refute_includes table.columns.map { |column| column.key.to_s }, "body"
  end

  def test_widgets_are_site_charts
    widgets = RecordingStudioMessages::Admin::Widgets::ALL

    assert_equal 4, widgets.length
    widgets.each do |widget|
      assert_equal :chart, widget.type
      assert_equal :site, widget.blast_radius
    end
    assert_equal :column, widgets.last.chart_type
  end

  def test_line_series_reads_chart_series_for_the_site
    calls = []
    original = RecordingStudioMetrics::Admin.method(:chart_series)
    RecordingStudioMetrics::Admin.define_singleton_method(:chart_series) do |identifier, **kwargs|
      calls << [identifier, kwargs]
      [{ name: "Messages sent over time", data: [{ x: Date.new(2026, 11, 30), y: 4 }] }]
    end
    context = Object.new
    series = RecordingStudioMessages::Admin::Widgets.line_series("messages.sent_over_time", context)

    assert_equal ["messages.sent_over_time"], calls.map(&:first)
    assert_equal context, calls.first.last[:admin_context]
    assert_equal true, calls.first.last[:site_authorized]
    assert_equal :site, calls.first.last[:scope]
    assert_equal [{ name: "Messages sent over time", data: [{ x: "2026-11-30", y: 4 }] }], series
  ensure
    RecordingStudioMetrics::Admin.define_singleton_method(:chart_series, original) if original
  end

  def test_conversion_series_follows_the_metric_bucket_order
    rows = [{ name: "Contact intent conversion", data: [{ x: nil, y: 1 }, { x: nil, y: 2 }, { x: nil, y: 3 }] }]
    original = RecordingStudioMetrics::Admin.method(:chart_series)
    RecordingStudioMetrics::Admin.define_singleton_method(:chart_series) do |identifier, **_kwargs|
      raise "unexpected metric #{identifier}" unless identifier == "contact_intents.converted"

      rows
    end
    series = RecordingStudioMessages::Admin::Widgets.conversion_series(Object.new)

    assert_equal [{
      name: "Contact requests",
      data: [{ x: "Converted", y: 1 }, { x: "Expired", y: 2 }, { x: "Pending", y: 3 }]
    }], series
  ensure
    RecordingStudioMetrics::Admin.define_singleton_method(:chart_series, original) if original
  end

  def test_conversation_path_uses_the_engine_mount
    queries = RecordingStudioMessages::Admin::Queries
    row = Struct.new(:recording_id).new("abc")

    assert_nil queries.conversation_path(row)

    with_mount_prefix("/recording_studio_messages") do
      assert_equal "/recording_studio_messages/message_groups/abc", queries.conversation_path(row)
    end
    with_mount_prefix(nil) do
      assert_nil queries.conversation_path(row)
    end
  end

  def test_labels_follow_capability_helpers
    queries = RecordingStudioMessages::Admin::Queries
    parent = Struct.new(:recordable, :recordable_type).new(Struct.new(:name).new("Studio Workspace"), "Workspace")
    recording = Struct.new(:recordable_type, :parent_recording, :recordable).new(
      RecordingStudioMessages::MESSAGE_MOUNT_TYPE, parent, Struct.new(:key).new("inbox")
    )
    mount = Object.new
    mount.instance_variable_set(:@message_center_recording, recording)
    original = queries.method(:recording_for)
    queries.define_singleton_method(:recording_for) { |_mount| recording }
    mode = RecordingStudioMessages::MountAccess.method(:mode)
    inherited = RecordingStudioMessages::MountAccess::INHERITED
    RecordingStudioMessages::MountAccess.define_singleton_method(:mode) { |_recording| inherited }

    assert_equal "Studio Workspace · Workspace", queries.parent_label(mount)
    assert_equal "Inherited", queries.access_label(mount)
    assert_equal "No", queries.public_contact_label(mount)
    assert_equal "Open", queries.membership_label(mount)
  ensure
    queries.define_singleton_method(:recording_for, original) if original
    RecordingStudioMessages::MountAccess.define_singleton_method(:mode, mode) if mode
  end

  def test_contact_status_labels
    queries = RecordingStudioMessages::Admin::Queries
    intent = Struct.new(:message_group_id, :expires_at)

    assert_equal "Pending", queries.intent_status(intent.new(nil, 1.hour.from_now))
    assert_equal "Expired", queries.intent_status(intent.new(nil, 1.hour.ago))
    assert_equal "Converted", queries.intent_status(intent.new("group", 1.hour.ago))
  end

  def test_open_url_is_omitted_without_a_recording_id
    action = RecordingStudioMessages::Admin::ConversationsScreen.table.actions.first
    row = Struct.new(:recording_id).new(nil)

    assert_nil action.url.call(row, nil)
  end

  private

  def column_keys(table)
    table.columns.map { |column| column.key.to_s }
  end

  def sortable_keys(table)
    table.columns.select(&:sortable).map { |column| column.key.to_s }
  end

  def with_mount_prefix(prefix)
    queries = RecordingStudioMessages::Admin::Queries
    original = queries.method(:mount_prefix)
    queries.define_singleton_method(:mount_prefix) { prefix }
    yield
  ensure
    queries.define_singleton_method(:mount_prefix, original) if original
  end
end
