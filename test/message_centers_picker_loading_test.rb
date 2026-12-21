# frozen_string_literal: true

require "test_helper"

class MessageCentersPickerLoadingTest < Minitest::Test
  def test_picker_modal_loads_the_list_behind_two_skeleton_rows
    modal = read_view("_modal.html.erb")
    loading = read_view("_loading.html.erb")
    picker_frame = read_view("_picker_frame.html.erb")
    index = read_view("index.html.erb")
    helper = File.read(File.expand_path("../app/helpers/recording_studio_messages/message_center_helper.rb", __dir__))
    controller = File.read(
      File.expand_path("../app/controllers/recording_studio_messages/message_centers_controller.rb", __dir__)
    )
    panel_frame = File.read(
      File.expand_path("../app/views/recording_studio_messages/message_groups/_panel_frame.html.erb", __dir__)
    )

    assert_includes helper, 'PICKER_FRAME_ID = "messages-message-centers-picker"'
    assert_includes helper, "PICKER_LOADING_ROWS = 2"
    assert_includes modal, "PICKER_FRAME_ID"
    assert_includes modal, "loading: :lazy"
    assert_includes modal, 'target: "_top"'
    assert_includes modal, "message_centers/loading"
    assert_includes modal, "local_assigns.key?(:rows)"
    assert_includes loading, "FlatPack::Skeleton::Component"
    assert_includes loading, "FlatPack::Stack::Component.new(gap: :sm, align: :start)"
    stack = loading[/FlatPack::Stack::Component\.new\(gap: :sm, align: :start\) do.*?<% end %>/m]
    assert_includes stack, "width: title_widths[index]"
    assert_includes stack, "width: subtitle_widths[index]"
    assert_includes loading, "PICKER_LOADING_ROWS"
    assert_includes loading, 'role="status"'
    assert_includes loading, 'aria-hidden="true"'
    assert_includes loading, "message_centers.loading"
    refute_includes loading, "Badge"
    refute_includes loading, "Spinner"
    assert_includes picker_frame, "PICKER_FRAME_ID"
    assert_includes picker_frame, "message_centers/list"
    refute_includes index, "PICKER_FRAME_ID"
    refute_includes index, "message_centers/loading"
    assert_includes controller, "picker_frame_request?"
    assert_includes controller, "PICKER_FRAME_ID"
    assert_includes panel_frame, "FlatPack::Spinner::Component"
    assert_includes panel_frame, "messages-panel-loading"
  end

  private

  def read_view(name)
    File.read(
      File.expand_path("../app/views/recording_studio_messages/message_centers/#{name}", __dir__)
    )
  end
end
