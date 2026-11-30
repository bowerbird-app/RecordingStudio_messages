# frozen_string_literal: true

module RecordingStudioMessages
  module Admin
    module Widgets
      METRIC_PARAMS = { site_authorized: true, scope: :site }.freeze
      CONVERSION_LABELS = %w[Converted Expired Pending].freeze
      LINE_CHART_OPTIONS = { xaxis: { labels: { show: false } } }.freeze

      module_function

      def line_series(identifier, context)
        Array(chart_series(identifier, context)).map { |row| series_row(row) }
      end

      def conversion_series(context)
        points = series_points(chart_series("contact_intents.converted", context))
        [{ name: "Contact requests", data: conversion_points(points) }]
      end

      def chart_series(identifier, context)
        RecordingStudioMetrics::Admin.chart_series(identifier, admin_context: context, **METRIC_PARAMS)
      end

      def series_row(row)
        { name: row[:name] || row["name"], data: series_points([row]).map { |point| point_xy(point) } }
      end

      def series_points(series)
        row = Array(series).first
        return [] unless row.is_a?(Hash)

        Array(row[:data] || row["data"])
      end

      def point_xy(point)
        { x: iso_x(point_value(point, :x)), y: point_value(point, :y).to_i }
      end

      def conversion_points(points)
        CONVERSION_LABELS.each_with_index.map do |label, index|
          { x: label, y: point_value(points[index], :y).to_i }
        end
      end

      def point_value(point, key)
        return unless point.is_a?(Hash)

        point[key] || point[key.to_s]
      end

      def iso_x(raw)
        return if raw.nil?
        return raw.iso8601 if raw.respond_to?(:iso8601)
        return raw.strftime("%Y-%m-%d") if raw.respond_to?(:strftime)

        raw.to_s
      end

      def screen_path(context, key)
        context.admin_screen_path(key)
      end

      MESSAGES_SENT = RecordingStudioAdmin::Widget.new("widgets.message_centers.messages_sent") do
        type :chart
        chart_type :line
        title "Messages sent"
        info "Each line someone sent."
        hide_change
        hide_period
        blast_radius :site
        series { |context| Widgets.line_series("messages.sent_over_time", context) }
        chart_options { LINE_CHART_OPTIONS }
        link_to { |context| Widgets.screen_path(context, "conversations") }
        link_label "Conversations"
      end

      CONVERSATIONS_STARTED = RecordingStudioAdmin::Widget.new("widgets.message_centers.conversations_started") do
        type :chart
        chart_type :line
        title "Conversations"
        info "New conversations."
        hide_change
        hide_period
        blast_radius :site
        series { |context| Widgets.line_series("message_groups.created_over_time", context) }
        chart_options { LINE_CHART_OPTIONS }
        link_to { |context| Widgets.screen_path(context, "conversations") }
        link_label "Conversations"
      end

      CONTACT_REQUESTS = RecordingStudioAdmin::Widget.new("widgets.message_centers.contact_requests") do
        type :chart
        chart_type :line
        title "Contact requests"
        info "People who wrote in from the public form."
        hide_change
        hide_period
        blast_radius :site
        series { |context| Widgets.line_series("contact_intents.submitted_over_time", context) }
        chart_options { LINE_CHART_OPTIONS }
        link_to { |context| Widgets.screen_path(context, "contact_requests") }
        link_label "Contact requests"
      end

      CONTACT_STATUS = RecordingStudioAdmin::Widget.new("widgets.message_centers.contact_status") do
        type :chart
        chart_type :column
        title "Contact request status"
        info "Pending, expired, or turned into a conversation."
        hide_change
        hide_period
        blast_radius :site
        series { |context| Widgets.conversion_series(context) }
        link_to { |context| Widgets.screen_path(context, "contact_requests") }
        link_label "Contact requests"
      end

      ALL = [MESSAGES_SENT, CONVERSATIONS_STARTED, CONTACT_REQUESTS, CONTACT_STATUS].freeze
    end
  end
end
