# frozen_string_literal: true

require "test_helper"

class MessageCenterPickerModalHelperTest < Minitest::Test
  def test_public_helper_replaces_private_modal_markup
    helper = File.read(
      File.expand_path("../app/helpers/recording_studio_messages/message_center_helper.rb", __dir__)
    )
    page_nav_helper = File.read(
      File.expand_path("../app/helpers/recording_studio_messages/message_center_page_nav_helper.rb", __dir__)
    )
    picker = File.read(
      File.expand_path("../app/views/recording_studio_messages/message_centers/_picker.html.erb", __dir__)
    )

    assert_includes helper, "def message_center_picker_modal(title: nil, root: nil)"
    assert_includes helper, "remember_message_center_picker_root(root)"
    assert_includes helper, "request.env[PICKER_MODAL_KEY]"
    assert_includes helper, "title.presence || RecordingStudioMessages.message_center_title"
    assert_includes helper, "message_center_picker_modal"
    refute_includes helper, "messages_picker_modal_markup"
    refute_includes page_nav_helper, "messages_picker_modal_markup"
    refute_includes page_nav_helper, "PICKER_MODAL_KEY"
    assert_includes picker, "message_center_picker_modal"
    refute_includes picker, "messages_picker_modal_markup"
  end
end
