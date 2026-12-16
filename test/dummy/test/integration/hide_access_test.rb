# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class HideAccessTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @customer = User.find_by!(email: "casey@example.com")
    @original_options = RecordingStudio.capability_options(:messages, for: Workspace)
  end

  teardown do
    restore_workspace_messages_options!
  end

  test "unlocked mount still shows plus access when hide_access is unset" do
    sign_in @staff
    get recording_studio_messages.message_group_path(DummyCatalog.empty_group_recording)

    assert_response :success
    assert_includes response.body, "Manage access"
    refute_includes response.body, "+ Access"
    assert_match(/--fp-avatar-overlap|flat-pack--avatar/i, response.body)
    refute RecordingStudioMessages.hide_access?(DummyCatalog.support_mount_recording)
    refute RecordingStudioMessages.membership_locked?(DummyCatalog.support_mount_recording)

    get recording_studio_messages.message_group_path(DummyCatalog.support_group_recording)

    assert_response :success
    assert_match(/--fp-avatar-overlap|flat-pack--avatar/i, response.body)
  end

  test "hide_access hides Access UI without locking grants or My messages" do
    hide_support_access!

    mount = DummyCatalog.support_mount_recording
    empty_group = DummyCatalog.empty_group_recording
    support_group = DummyCatalog.support_group_recording

    assert RecordingStudioMessages.hide_access?(mount)
    assert RecordingStudioMessages.hide_access_for_group?(empty_group)
    refute RecordingStudioMessages.membership_locked?(mount)
    refute RecordingStudioMessages.membership_locked_for_group?(empty_group)

    Current.actor = @staff
    empty_html = render_panel(empty_group)
    support_html = render_panel(support_group)

    refute_includes empty_html, "+ Access"
    refute_includes support_html, "Manage access"
    refute_includes support_html, "+ Access"
    assert_match(/--fp-avatar-overlap|flat-pack--avatar/i, support_html)

    grant = RecordingStudioAccessible.grant_access(
      recording: empty_group,
      actor: @customer,
      role: :view,
      manager_actor: @staff
    )
    assert grant.success?, grant.error.to_s
    assert_includes RecordingStudioMessages.granted_actors(empty_group).map(&:email), @customer.email

    assert RecordingStudioAccessible::AccessManagementPolicy.allowed?(
      recording: empty_group,
      actor: @staff
    )

    inbox_ids = RecordingStudioMessages.my_group_recordings(actor: @customer).map(&:id)
    assert_includes inbox_ids, support_group.id
  end

  test "hide_access panel via show omits plus access" do
    hide_support_access!
    sign_in @staff

    get recording_studio_messages.message_group_path(DummyCatalog.empty_group_recording)

    assert_response :success
    refute_includes response.body, "+ Access"
  end

  test "a viewer sees faces and no plus access when hide_access is on" do
    hide_support_access!
    sign_in @customer

    get recording_studio_messages.message_group_path(DummyCatalog.support_group_recording)

    assert_response :success
    refute_includes response.body, "+ Access"
    refute_includes response.body, "Manage access"
    assert_match(/--fp-avatar-overlap|flat-pack--avatar/i, response.body)
  end

  private

  def hide_support_access!
    RecordingStudio.set_capability_options(
      :messages,
      on: Workspace,
      keys: [:support],
      hide_access: [:support],
      contacts: DummyCatalog::CONTACTS
    )
  end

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

  def render_panel(group_recording)
    RecordingStudioMessages::MessageGroupsController.render(
      partial: "recording_studio_messages/message_groups/panel",
      locals: {
        group_recording: group_recording,
        message_recordings: RecordingStudioMessages.message_recordings(group_recording),
        current_actor: @staff
      }
    )
  end
end
