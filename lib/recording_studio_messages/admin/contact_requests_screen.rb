# frozen_string_literal: true

module RecordingStudioMessages
  module Admin
    class ContactRequestsScreen < RecordingStudioAdmin::Screen
      key "contact_requests"
      icon :envelope
      title "Contact requests"
      subtitle "Name, email, and whether it became a conversation."
      blast_radius :site

      CENTER_VALUE = ->(row, _context) { Queries.message_center_key(row) }
      STATUS_VALUE = ->(row, _context) { Queries.intent_status(row) }

      query { |_context| Queries.contact_requests }

      table do
        title "Contact requests"
        column :submitted_name, title: "Name"
        column :email, title: "Email"
        column :message_center, title: "Message center", sortable: false, value: CENTER_VALUE
        column :status, title: "Status", sortable: false, value: STATUS_VALUE
        column :created_at, title: "Submitted"
        column :expires_at, title: "Expires"
        paginate per_page: 25
        default_sort :created_at, direction: :desc
      end
    end
  end
end
