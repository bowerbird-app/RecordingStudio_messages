# frozen_string_literal: true

require "digest"

module RecordingStudioMessages
  module Services
    class MessagesOverview
      # Dashboard fragment version for the combined messages card.
      # Dashboard already stores the actor and the root beside this value.
      # The stamp still names the actor, each read cursor, grant changes,
      # ancestor grants, manager recordings, and the names the card shows.
      class CacheKey
        include Sql
        include Grants
        include Names

        FRAGMENT = "messages-overview-v2"
        ACCESS_TYPE = "RecordingStudio::Access"

        def self.for(context, config)
          new(context, config).to_s
        end

        def initialize(context, config)
          @context = context
          @config = config
        end

        def to_s
          return if actor.blank?

          cache_tokens.join("/")
        end

        private

        def cache_tokens
          [
            FRAGMENT, actor_token, mine_token, limit_token, title_token,
            mount_token, locale_token, visible_stamp, read_stamp, grant_stamp, name_stamp
          ]
        end

        def actor
          return @actor if defined?(@actor)

          @actor = actor_from(@context)
        end

        def actor_from(context)
          return if context.nil?
          return context.actor if context.respond_to?(:actor)

          context
        end

        def options
          @options ||= begin
            raw = @config.respond_to?(:to_h) ? @config.to_h : {}
            raw.transform_keys(&:to_sym)
          end
        end

        def mine?
          options.fetch(:mine, true) == true
        end

        def limit
          Services::MessagesOverview.checked_limit(
            options.fetch(:limit, Services::MessagesOverview::PREVIEW_LIMIT)
          )
        end

        def mounts
          @mounts ||= Sources.parse(options.fetch(:mounts, []), @context)
        end

        def query
          @query ||= Query.new(actor:, mine: mine?, mounts:, limit:)
        end

        def locale_token
          I18n.locale.to_s
        end

        def visible_stamp
          scope = query.ranked_scope
          return "0/none/none" if scope.nil?

          stamp_row(visible_row(scope), "count", "latest_message_at", "latest_group_at")
        end

        def visible_row(scope)
          connection.select_one(visible_sql(scope)) || {}
        end

        def read_stamp
          rows = connection.select_all(read_sql).to_a
          pairs = rows.map { |row| read_pair(row) }
          "#{pairs.size}/#{digest_token(pairs)}"
        end

        def read_pair(row)
          "#{row['message_group_recording_id']}:#{time_token(row['last_read_at'])}"
        end

        def stamp_row(row, count_key, *time_keys)
          stamps = time_keys.map { |key| time_token(row[key]) }
          "#{row[count_key].to_i}/#{stamps.join('/')}"
        end

        def actor_type
          RecordingStudioAccessible::ActorType.for(actor)
        end

        def digest_token(parts)
          Digest::SHA256.hexdigest(Array(parts).join("\n"))[0, 16]
        end

        def time_token(time)
          return "none" if time.blank?

          parsed = time.respond_to?(:utc) ? time : Time.zone.parse(time.to_s)
          parsed.utc.iso8601(6)
        end

        def quoted(value)
          connection.quote(value)
        end

        def quoted_ids(ids)
          ids.map { |id| quoted(id) }.join(", ")
        end

        def connection
          RecordingStudio::Recording.connection
        end
      end
    end
  end
end
