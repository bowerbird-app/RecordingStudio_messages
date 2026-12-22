# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessagesOverview
      PREVIEW_LIMIT = 5
      Mount = Data.define(:recording, :label)
      Entry = Data.define(:group, :label, :inbox)

      def self.build(actor:, title: nil, mine: true, mounts: [], limit: PREVIEW_LIMIT, context: nil)
        enabled = mine == true
        list = Sources.parse(mounts, context)
        query = Query.new(actor:, mine: enabled, mounts: list, limit: checked_limit(limit))
        loaded(actor, checked_title(title, context), query, Labels.new(actor:, mine: enabled, mounts: list))
      end

      def self.loaded(actor, title, query, labels)
        groups = query.groups
        entries = groups.map { |group| Entry.new(group, *labels.pair(group)) }
        unread = groups.empty? ? 0 : query.unread_count
        new(actor:, title:, entries:, unread_count: unread, limit: query.limit)
      end

      def self.checked_limit(limit)
        number = Integer(limit)
        raise ArgumentError, "limit must be at least 1" if number < 1

        number
      end

      def self.checked_title(title, context)
        text = Sources.call_with(title, context).to_s.strip
        text.presence || Copy.t("message_centers.title")
      end

      private_class_method :loaded, :checked_title

      def initialize(actor:, title:, entries:, unread_count:, limit:)
        @actor = actor
        @title = title
        @entries = entries
        @unread_count = unread_count
        @limit = limit
      end

      attr_reader :actor, :title, :entries, :unread_count, :limit

      def empty?
        entries.empty?
      end
    end
  end
end

require_relative "messages_overview/sources"
require_relative "messages_overview/labels"
require_relative "messages_overview/query"
require_relative "messages_overview/cache_key_sql"
require_relative "messages_overview/cache_key_grants"
require_relative "messages_overview/cache_key_names"
require_relative "messages_overview/cache_key"
