# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class EmptyThreadTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  DEFAULT = "Nothing here yet. Write the first line."

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @original_options = RecordingStudio.capability_options(:messages, for: Workspace)
    I18n.backend.store_translations(
      :en,
      messages_empty_thread_test: {
        title: "Quiet inbox.",
        hint: "Start a line when you are ready."
      }
    )
  end

  teardown do
    restore_workspace_messages_options!
  end

  test "empty conversation keeps the default thread copy when empty_thread is unset" do
    sign_in @staff
    get recording_studio_messages.message_group_path(DummyCatalog.empty_group_recording)

    assert_response :success
    assert_includes response.body, DEFAULT
    assert_select ".fp-empty-state", count: 1
    assert_select ".fp-empty-state h3", text: DEFAULT
    assert_select "textarea[name='message[body]']"
    assert_select "[data-flat-pack-chat-panel-part=header]"
    refute_includes response.body, "chat-message-system-text-color"
    copy = RecordingStudioMessages.empty_thread_copy(DummyCatalog.empty_group_recording)
    assert_equal DEFAULT, copy.title
    assert_nil copy.hint
  end

  test "empty_thread title and hint replace the default copy" do
    RecordingStudio.set_capability_options(
      :messages,
      on: Workspace,
      keys: [:support],
      empty_thread: {
        title: "messages_empty_thread_test.title",
        hint: "messages_empty_thread_test.hint"
      },
      contacts: DummyCatalog::CONTACTS
    )

    copy = RecordingStudioMessages.empty_thread_copy(DummyCatalog.empty_group_recording)
    assert_equal "Quiet inbox.", copy.title
    assert_equal "Start a line when you are ready.", copy.hint

    html = RecordingStudioMessages::MessageGroupsController.render(
      partial: "recording_studio_messages/message_groups/message_list",
      locals: {
        group_recording: DummyCatalog.empty_group_recording,
        message_recordings: [],
        current_actor: @staff
      }
    )

    assert_includes html, "fp-empty-state"
    assert_includes html, "Quiet inbox."
    assert_includes html, "Start a line when you are ready."
    refute_includes html, DEFAULT
    refute_includes html, "chat-message-system-text-color"
  end

  test "empty_thread title without hint keeps the default off and omits a hint line" do
    RecordingStudio.set_capability_options(
      :messages,
      on: Workspace,
      keys: [:support],
      empty_thread: { title: "Quiet inbox." },
      contacts: DummyCatalog::CONTACTS
    )

    copy = RecordingStudioMessages.empty_thread_copy(DummyCatalog.empty_group_recording)
    assert_equal "Quiet inbox.", copy.title
    assert_nil copy.hint
  end

  private

  def restore_workspace_messages_options!
    if @original_options
      RecordingStudio.set_capability_options(:messages, on: Workspace, **@original_options)
    else
      RecordingStudio.set_capability_options(
        :messages,
        on: Workspace,
        keys: [:support],
        contacts: DummyCatalog::CONTACTS
      )
    end
  end
end
