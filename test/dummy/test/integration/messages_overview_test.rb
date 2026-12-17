# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class MessagesOverviewIntegrationTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
  end

  test "staff sees my messages and the press center in one card" do
    sign_in @staff
    get dummy_messages_overview_path

    assert_response :success
    assert_select "html[data-theme='rounded']"
    assert_select "[class*='md:grid-cols-2'] [data-messages-overview=ready]"
    assert_select "h2 a[href=?][data-turbo-frame=_top]", recording_studio_messages.message_centers_path, text: "Messages"
    assert_select "[data-messages-overview] a[href=?][data-turbo-frame=_top]",
                  recording_studio_messages.my_message_path(DummyCatalog.support_group_recording)
    assert_select "[data-messages-overview] a[href=?][data-turbo-frame=_top]",
                  recording_studio_messages.message_group_path(DummyCatalog.inbox_group_recording)
    assert_includes response.body, "My Messages"
    assert_includes response.body, "Press center"
    assert_includes response.body, "Studio help"
    assert_includes response.body, "Site inbox"
    refute_includes response.body, "Open conversation"
    assert_select "[aria-label$='unread']"
  end

  test "a person with no grants sees the compact empty state" do
    sign_in empty_actor
    get dummy_messages_overview_empty_path

    assert_response :success
    assert_select "[class*='md:grid-cols-2'] [data-messages-overview=empty]"
    assert_select "h2 a[href=?][data-turbo-frame=_top]", recording_studio_messages.message_centers_path, text: "Messages"
    assert_includes response.body, "No messages yet"
    refute_includes response.body, "Studio help"
    refute_includes response.body, "Site inbox"
    refute_includes response.body, "Did the press stills land?"
    assert_select "[aria-label$='unread']", count: 0
  end

  private

  def empty_actor
    user = User.find_or_create_by!(email: "overview-empty@example.com") do |record|
      record.password = "Password"
      record.password_confirmation = "Password"
      record.name = "Empty Overview"
    end
    user.update_column(:confirmed_at, Time.current) if user.respond_to?(:confirmed_at) && user.confirmed_at.nil?
    user
  end
end
