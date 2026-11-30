# frozen_string_literal: true

module RecordingStudioMessages
  module Admin
    class MessageCentersScreen < RecordingStudioAdmin::Screen
      key "message_centers"
      icon :inbox
      title "Message centers"
      subtitle "Who can join, and how many conversations."
      blast_radius :site

      PARENT_TYPE_FILTER = lambda { |relation, value, _context|
        Queries.filter_parent_type(relation, value)
      }
      KEY_FILTER = ->(relation, value, _context) { Queries.filter_key(relation, value) }
      ACCESS_FILTER = ->(relation, value, _context) { Queries.filter_access(relation, value) }
      PUBLIC_CONTACT_FILTER = lambda { |relation, value, _context|
        Queries.filter_public_contact(relation, value)
      }
      PARENT_VALUE = ->(row, _context) { Queries.parent_label(row) }
      ACCESS_VALUE = ->(row, _context) { Queries.access_label(row) }
      PUBLIC_CONTACT_VALUE = ->(row, _context) { Queries.public_contact_label(row) }
      MEMBERSHIP_VALUE = ->(row, _context) { Queries.membership_label(row) }
      CONVERSATION_COUNT_VALUE = ->(row, _context) { Queries.count_attribute(row, "conversation_count") }

      filter :parent_type, label: "Parent type", options: -> { Queries.parent_type_options }, apply: PARENT_TYPE_FILTER
      filter :center_key, label: "Key", options: -> { Queries.key_options }, apply: KEY_FILTER
      filter :access, label: "Access", options: -> { Queries.access_options }, apply: ACCESS_FILTER
      filter :public_contact,
             label: "Public contact",
             options: -> { Queries.public_contact_options },
             apply: PUBLIC_CONTACT_FILTER

      query { |_context| Queries.mounts }

      table do
        title "Message centers"
        column :parent, title: "Parent", sortable: false, value: PARENT_VALUE
        column :key, title: "Key"
        column :access, title: "Access", sortable: false, value: ACCESS_VALUE
        column :public_contact, title: "Public contact", sortable: false, value: PUBLIC_CONTACT_VALUE
        column :membership, title: "Membership", sortable: false, value: MEMBERSHIP_VALUE
        column :conversation_count, title: "Conversations", sortable: false, value: CONVERSATION_COUNT_VALUE
        paginate per_page: 25
        default_sort :key, direction: :asc
      end
    end
  end
end
