# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class MessageCenterPickerModalHelperTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @previous_actor = Current.actor
    @owner = user("Owner")
    Current.actor = @owner
    @workspace = Workspace.create!(name: "Modal #{SecureRandom.hex(3)}")
    @root = owned_root(@workspace)
    @root.ensure_message_mount("support", actor: @owner)
  end

  teardown do
    Current.actor = @previous_actor
  end

  test "message_center_picker_modal renders the modal without a trigger button" do
    sign_in @owner
    get dummy_picker_modal_path

    assert_response :success
    assert_picker_modal
    refute_select "a[data-message-center-picker]"
    refute_select "button[data-message-center-picker]"
  end

  test "custom title overrides the default modal title" do
    sign_in @owner
    get dummy_picker_modal_path(title: "Studio inbox")

    assert_response :success
    assert_select "#{modal_selector} h2", text: "Studio inbox"
    refute_select "#{modal_selector} h2", text: RecordingStudioMessages.message_center_title
  end

  test "blank or missing title uses the message center title" do
    sign_in @owner

    get dummy_picker_modal_path
    assert_response :success
    assert_select "#{modal_selector} h2", text: RecordingStudioMessages.message_center_title

    get dummy_picker_modal_path(title: "")
    assert_response :success
    assert_select "#{modal_selector} h2", text: RecordingStudioMessages.message_center_title
  end

  test "root sets root_id on the turbo frame src" do
    sign_in @owner
    get dummy_picker_modal_path(root_id: @root.id)

    assert_response :success
    frame = "#{modal_selector} turbo-frame##{RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID}"
    assert_select "#{frame}[src=?]", recording_studio_messages.message_centers_path(root_id: @root.id)
  end

  test "calling the modal twice in one request renders it once" do
    sign_in @owner
    get dummy_picker_modal_twice_path

    assert_response :success
    assert_select modal_selector, count: 1
    assert_select "#{modal_selector} h2", text: RecordingStudioMessages.message_center_title
    refute_select "#{modal_selector} h2", text: "Other"
  end

  test "combining the modal with message_center_picker renders it once" do
    sign_in @owner

    get dummy_picker_modal_with_picker_path
    assert_response :success
    assert_select modal_selector, count: 1
    assert_select "a[data-message-center-picker=true]"

    get dummy_picker_then_modal_path
    assert_response :success
    assert_select modal_selector, count: 1
    assert_select "a[data-message-center-picker=true]"
  end

  test "combining the modal with messages_register_center_page_nav renders it once" do
    sign_in @owner

    get dummy_picker_modal_with_nav_path
    assert_response :success
    assert_select modal_selector, count: 1

    get dummy_nav_then_modal_path
    assert_response :success
    assert_select modal_selector, count: 1
  end

  private

  def modal_selector
    "##{RecordingStudioMessages::MessageCenterHelper::MODAL_ID}"
  end

  def assert_picker_modal
    frame = "#{modal_selector} turbo-frame##{RecordingStudioMessages::MessageCenterHelper::PICKER_FRAME_ID}"
    assert_select "#{modal_selector} h2", text: RecordingStudioMessages.message_center_title
    assert_select frame
    assert_select "#{frame}[src=?]", recording_studio_messages.message_centers_path
    assert_select "#{frame}[loading=lazy]"
    assert_select "#{frame}[target=_top]"
    assert_select "#{modal_selector} [data-message-centers-loading] ul.flat-pack-list.flat-pack-list-divided > li",
                  count: RecordingStudioMessages::MessageCenterHelper::PICKER_LOADING_ROWS
    assert_select "#{modal_selector} [data-message-centers-loading][role=status][aria-label=?]",
                  "Loading messages",
                  count: 1
    assert_includes response.body, "document.body.appendChild(messageCenterModal)"
    assert_includes response.body, "preventDefault"
    assert_includes response.body, "data-message-center-picker"
  end

  def user(name)
    User.create!(
      email: "#{name.parameterize}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      confirmed_at: Time.current,
      name: name
    )
  end

  def owned_root(recordable)
    root = RecordingStudio.create_root_recording!(recordable, actor: @owner)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: @owner)
    raise result.error if result.failure?

    root
  end
end
