# frozen_string_literal: true

module RecordingStudioMessages
  module Api
    module ResponseSchemas
      module_function

      def responses_for(action)
        entry = SCHEMAS.fetch(action.to_sym)
        json_response(entry.fetch(:description), entry.fetch(:schema))
      end

      def json_response(description, schema)
        {
          "200" => {
            description:,
            content: { "application/json" => { schema: } }
          }
        }
      end

      def object(description, properties)
        { type: "object", description:, properties:, additionalProperties: true }.freeze
      end

      def recording(kind, type_name, parent, extra)
        {
          id: field("string", "The #{kind} recording id."),
          type: field("string", type_name),
          root_id: nullable("The root recording id. Null when this recording has no root."),
          parent_id: nullable(parent),
          created_at: field("string", "When this recording was created, as UTC ISO 8601.")
        }.merge(extra)
      end

      def field(type, description)
        { type:, description: }
      end

      def nullable(description)
        { type: %w[string null], description: }
      end

      def list_field(description, item)
        { type: "array", description:, items: item }
      end

      def entry(description, properties = nil, **fields)
        { description:, schema: object(description, properties || fields) }
      end

      def conversation_page(description)
        entry(description, page("One conversation.", CONVERSATION_FIELDS, "Conversations on this page."))
      end

      def message_list(description)
        entry(description, { records: list_field(MESSAGE_RECORDS, object("One message.", MESSAGE_FIELDS)) })
      end

      def page(item_description, item_fields, records_description)
        {
          records: list_field(records_description, object(item_description, item_fields)),
          after_id: AFTER_ID
        }
      end

      CONVERSATION_PARENT = "The message center mount id. Null when this conversation has no parent."
      MESSAGE_PARENT = "The conversation id. Null when this message has no parent."
      MESSAGE_RECORDS = "Messages in this conversation, oldest first."
      AFTER_ID_TEXT = "The last conversation id on this page when another page exists. Null on the last page."

      CONVERSATION_FIELDS = recording(
        "conversation",
        "MessageGroup.",
        CONVERSATION_PARENT,
        { title: field("string", "The conversation name for the caller. A stored name wins.") }
      ).freeze

      MESSAGE_FIELDS = recording(
        "message",
        "Message.",
        MESSAGE_PARENT,
        { body: nullable("The message text. Null when the line has no text.") }
      ).freeze

      AFTER_ID = nullable(AFTER_ID_TEXT).freeze
      UNREAD_FIELDS = { unread_count: field("integer", "The number of unread conversations.") }.freeze

      SCHEMAS = {
        list_conversations: conversation_page(
          "Conversations on this message center, with after_id null on the last page."
        ),
        create_group: entry("The new conversation.", CONVERSATION_FIELDS),
        read_thread: message_list("Messages in this conversation, oldest first."),
        send_message: entry("The new message.", MESSAGE_FIELDS),
        rename_group: entry("The conversation after the rename.", CONVERSATION_FIELDS),
        mark_read: entry(
          "The conversation after it is marked read. The response has no read cursor.",
          CONVERSATION_FIELDS
        ),
        unread_count: entry(
          "How many conversations on this message center are unread for this actor.",
          UNREAD_FIELDS
        ),
        list_my_messages: conversation_page(
          "Your conversations across message centers, with after_id null on the last page."
        ),
        read_my_messages: message_list("Messages in one of your conversations, oldest first."),
        send_my_message: entry("The new message.", MESSAGE_FIELDS),
        mark_my_message_read: entry(
          "The conversation after it is marked read. The response has no read cursor.",
          CONVERSATION_FIELDS
        ),
        count_unread_my_messages: entry("How many of your conversations are unread.", UNREAD_FIELDS),
        contact: entry(
          "The conversation and message created for this contact.",
          conversation: object("The new conversation.", CONVERSATION_FIELDS),
          message: object("The new message.", MESSAGE_FIELDS)
        )
      }.freeze
    end
  end
end
