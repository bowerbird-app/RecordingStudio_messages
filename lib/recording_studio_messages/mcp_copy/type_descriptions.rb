# frozen_string_literal: true

require_relative "../api/tool_descriptions"

module RecordingStudioMessages
  module McpCopy
    module TypeDescriptions
      MESSAGE_MOUNT = Api::ToolDescriptions::MESSAGE_MOUNT
      MESSAGE_GROUP = Api::ToolDescriptions::MESSAGE_GROUP
      MESSAGE = Api::ToolDescriptions::MESSAGE

      BY_TYPE = {
        RecordingStudioMessages::MESSAGE_MOUNT_TYPE => MESSAGE_MOUNT,
        RecordingStudioMessages::MESSAGE_GROUP_TYPE => MESSAGE_GROUP,
        RecordingStudioMessages::MESSAGE_TYPE => MESSAGE
      }.freeze

      module_function

      def copy_for(names)
        BY_TYPE.merge(
          RecordingStudioMessages::MESSAGE_GROUP_TYPE => message_group(names)
        )
      end

      def message_group(names)
        return MESSAGE_GROUP if names[:create_group]

        format(Api::ToolDescriptions::MESSAGE_GROUP_FORMAT, **Api::ToolDescriptions::API_FILL, start_clause: "")
      end
    end
  end
end
