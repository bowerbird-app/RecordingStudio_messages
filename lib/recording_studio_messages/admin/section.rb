# frozen_string_literal: true

module RecordingStudioMessages
  module Admin
    class Section < RecordingStudioAdmin::Section
      key "message_centers"
      icon :inbox
      title "Message centers"
      subtitle "Every place people talk on this site."
      blast_radius :site

      link :message_centers,
           text: "Message centers",
           url: ->(context) { context.admin_screen_path("message_centers") },
           style: :secondary

      link :conversations,
           text: "Conversations",
           url: ->(context) { context.admin_screen_path("conversations") },
           style: :secondary

      link :contact_requests,
           text: "Contact requests",
           url: ->(context) { context.admin_screen_path("contact_requests") },
           style: :secondary

      widget "widgets.message_centers.messages_sent"
      widget "widgets.message_centers.conversations_started"
      widget "widgets.message_centers.contact_requests"
      widget "widgets.message_centers.contact_status"
    end
  end
end
