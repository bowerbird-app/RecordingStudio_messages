# frozen_string_literal: true

module RecordingStudioMessages
  module Admin
    module_function

    def register!
      return unless defined?(::RecordingStudioAdmin)

      load_definitions!
      RecordingStudioAdmin.register_section(Section)
      RecordingStudioAdmin.register_screen(MessageCentersScreen)
      RecordingStudioAdmin.register_screen(ConversationsScreen)
      RecordingStudioAdmin.register_screen(ContactRequestsScreen)
      Widgets::ALL.each { |widget| RecordingStudioAdmin.register_widget(widget) }
      true
    end

    def load_definitions!
      require_relative "admin/queries"
      require_relative "admin/section"
      require_relative "admin/widgets"
      require_relative "admin/message_centers_screen"
      require_relative "admin/conversations_screen"
      require_relative "admin/contact_requests_screen"
    end
  end
end
