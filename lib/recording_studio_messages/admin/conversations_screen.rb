# frozen_string_literal: true

module RecordingStudioMessages
  module Admin
    class ConversationsScreen < RecordingStudioAdmin::Screen
      key "conversations"
      icon :chat_bubble_left_right
      title "Conversations"
      subtitle "Message text is not shown here."
      blast_radius :site

      MESSAGE_CENTER_FILTER = lambda { |relation, value, _context|
        Queries.filter_message_center(relation, value)
      }
      TITLE_FILTER = ->(relation, value, _context) { Queries.filter_title(relation, value) }
      CENTER_VALUE = ->(row, _context) { Queries.message_center_key(row) }
      MESSAGE_COUNT_VALUE = ->(row, _context) { Queries.count_attribute(row, "message_count") }
      PEOPLE_VALUE = ->(row, _context) { Queries.count_attribute(row, "people_count") }
      TAGS_VALUE = ->(row, _context) { Queries.tag_list(row) }
      OPEN_URL = ->(row, _context) { Queries.conversation_path(row) }

      filter :date_range, field: :last_message_at
      filter :message_center,
             label: "Message center",
             options: -> { Queries.message_center_options },
             apply: MESSAGE_CENTER_FILTER

      query { |_context| Queries.conversations }

      table do
        title "Conversations"
        filter :search, label: "Title", apply: TITLE_FILTER
        column :title, title: "Title"
        column :message_center, title: "Message center", sortable: false, value: CENTER_VALUE
        column :last_message_at, title: "Last message"
        column :message_count, title: "Messages", sortable: false, value: MESSAGE_COUNT_VALUE
        column :people_count, title: "People", sortable: false, value: PEOPLE_VALUE
        column :tag_list, title: "Tags", sortable: false, value: TAGS_VALUE
        action :open, text: "Open", icon: "arrow-top-right-on-square", url: OPEN_URL
        paginate per_page: 25
        default_sort :last_message_at, direction: :desc
      end
    end
  end
end
