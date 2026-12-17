# frozen_string_literal: true

module RecordingStudioMessages
  class MessagesOverview < ViewComponent::Base
    extend MessagesOverviewRegistration

    WIDGET_ID = :messages_overview

    def initialize(actor: nil, title: nil, mine: true, mounts: [],
                   limit: Services::MessagesOverview::PREVIEW_LIMIT, preparation: nil, **_dashboard)
      @source = preparation&.data || Services::MessagesOverview.build(actor:, title:, mine:, mounts:, limit:)
      super()
    end

    def call
      render(FlatPack::Card::Component.new(padding: :sm, class: "min-w-0 h-full", data: card_data)) do |card|
        card.header(padding: :sm) { header_row }
        card.body(padding: :none) { body_content }
      end
    end

    private

    def card_data
      { messages_overview: @source.empty? ? "empty" : "ready" }
    end

    def header_row
      render(FlatPack::Cluster::Component.new(align: :center, justify: :between, gap: :sm)) do
        safe_join([heading, unread_badge].compact)
      end
    end

    def heading
      render(FlatPack::Heading::Component.new(level: 2, size: :sm)) do
        render(FlatPack::Link::Component.new(href: inbox_href, data: { turbo_frame: "_top" })) do
          @source.title
        end
      end
    end

    def inbox_href
      helpers.recording_studio_messages.message_centers_path
    end

    def unread_badge
      return unless @source.unread_count.positive?

      render(
        FlatPack::Badge::Component.new(
          text: @source.unread_count.to_s,
          style: :primary,
          size: :sm,
          aria: { label: Copy.t("inbox_card.unread", count: @source.unread_count) }
        )
      )
    end

    def body_content
      return empty_state if @source.empty?

      render(FlatPack::List::Component.new(spacing: :dense)) do
        safe_join(conversation_rows.map { |row| inbox_row(row) })
      end
    end

    def empty_state
      render(
        FlatPack::EmptyState::Component.new(
          title: Copy.t("inbox_card.empty"),
          size: :sm,
          title_size: :sm,
          width: :full
        )
      )
    end

    def conversation_rows
      page = Services::InboxPage.new(@source.entries.map(&:group), actor: @source.actor)
      @source.entries.filter_map { |entry| row_for(entry, page) }
    end

    def row_for(entry, page)
      row = helpers.messages_inbox_row(entry.group, inbox: entry.inbox, page: page)
      return unless helpers.messages_inbox_row_complete?(row)

      row.merge(latest_sender: entry.label)
    end

    def inbox_row(row)
      render(FlatPack::Chat::InboxRow::Component.new(**full_page_row(row)))
    end

    def full_page_row(row)
      arguments = row.except(:title_frame_id)
      link = arguments[:link_arguments]
      return arguments unless link.is_a?(Hash)

      arguments.merge(link_arguments: link.merge(data: { turbo_frame: "_top" }))
    end
  end
end
