# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class GroupTitleInboxTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @customer = User.find_by!(email: "casey@example.com")
    @mount = DummyCatalog.support_mount_recording
  end

  test "a blank stored title still shows the conversation in the inbox" do
    sign_in @staff
    group = RecordingStudioMessages.create_group(
      @mount,
      actor: @staff,
      recipients: [ @customer ],
      body: "The quieter still is ready."
    )

    assert_nil group.recordable.title
    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_select "a[title=?]", "Casey Patron x Ada Staff"
    assert_includes response.body, "The quieter still is ready."

    get recording_studio_messages.message_group_path(group)
    assert_response :success
    assert_select "h1", count: 0
    assert_select "h2", text: "Casey Patron x Ada Staff"
    assert_select ".fp-inline-edit[title=?]", "Casey Patron x Ada Staff"

    get "/staff/message_center", params: { group_id: group.id }
    assert_response :success
    assert_select ".fp-inline-edit[title=?]", "Casey Patron x Ada Staff"
    assert_select "a[title=?]", "Casey Patron x Ada Staff"
  end

  test "a conversation title cannot break out of the document title script" do
    sign_in @staff
    attack = "</script><script>alert(1)</script>"
    group = RecordingStudioMessages.create_group(
      @mount,
      actor: @staff,
      recipients: [ @customer ],
      title: attack,
      body: "Still here."
    )

    get recording_studio_messages.message_group_path(group)

    assert_response :success
    refute_includes response.body, attack
    assert_includes response.body, "document.title = #{ERB::Util.json_escape(attack.to_json)}"
    assert_select "h2", text: attack
  end
end
