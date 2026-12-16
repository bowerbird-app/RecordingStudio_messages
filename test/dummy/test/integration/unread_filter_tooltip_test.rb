# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class UnreadFilterTooltipTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @customer = User.find_by!(email: "casey@example.com")
    @mount = DummyCatalog.support_mount_recording
    @show_unread = RecordingStudioMessages::Copy.t("inbox.filter_unread_only")
    @show_all = RecordingStudioMessages::Copy.t("inbox.filter_show_all")
  end

  test "my messages unread filter tooltip follows the filter" do
    sign_in @customer

    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select "a[aria-label=?][aria-pressed=false]", @show_unread
    assert_unread_filter_tooltip(@show_unread)

    get recording_studio_messages.my_messages_path(unread: 1)

    assert_response :success
    assert_select "a[aria-label=?][aria-pressed=true]", @show_all
    assert_unread_filter_tooltip(@show_all)
  end

  test "mount message center unread filter tooltip follows the filter" do
    sign_in @staff

    get recording_studio_messages.message_groups_path(mount_id: @mount.id)

    assert_response :success
    assert_unread_filter_tooltip(@show_unread)

    get recording_studio_messages.message_groups_path(mount_id: @mount.id, unread: 1)

    assert_response :success
    assert_unread_filter_tooltip(@show_all)
  end

  private

  def assert_unread_filter_tooltip(text)
    button = nil
    assert_select "a[aria-label=?][title=?]", text, text, count: 1 do |matches|
      button = matches.first
    end

    wrapper = tooltip_wrapper(button)
    assert wrapper, "expected the unread filter inside a Flatpack tooltip"
    assert_equal "bottom", wrapper["data-flat-pack--tooltip-placement-value"]
    assert_equal text, wrapper.at_css("[role=tooltip]").text.strip
    assert_includes wrapper.parent["class"].to_s.split, "shrink-0"
  end

  def tooltip_wrapper(node)
    current = node
    while current
      controllers = current["data-controller"].to_s.split
      return current if controllers.include?("flat-pack--tooltip")

      current = current.parent
    end
  end
end
