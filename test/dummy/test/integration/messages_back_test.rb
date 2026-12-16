# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class MessagesBackTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @staff = User.find_by!(email: "admin@admin.com")
    @mount = DummyCatalog.support_mount_recording
  end

  test "my messages backs to return_to when it is a same-origin path" do
    sign_in @staff
    get recording_studio_messages.my_messages_path(return_to: "/inbox")

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href='/inbox'][aria-label='Back']"
  end

  test "my messages backs to a same-origin referer" do
    sign_in @staff
    get recording_studio_messages.my_messages_path,
        headers: { "HTTP_REFERER" => referer("/inbox") }

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href='/inbox'][aria-label='Back']"
    assert_select "nav.flat-pack-page-nav a[aria-label='Close']", count: 0
  end

  test "my messages backs to the picker when referer and return_to are absent" do
    sign_in @staff
    get recording_studio_messages.my_messages_path

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label='Back']",
                  recording_studio_messages.message_centers_path
  end

  test "an off-site referer and an unsafe return_to are ignored" do
    sign_in @staff
    get recording_studio_messages.my_messages_path(return_to: "//evil.example/phish"),
        headers: { "HTTP_REFERER" => "https://evil.example/phish" }

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label='Back']",
                  recording_studio_messages.message_centers_path
  end

  test "javascript data and protocol-relative return_to values are ignored" do
    sign_in @staff
    %w[
      javascript:alert(1)
      data:text/html,phish
      /\\evil
      //evil.example/phish
      http://evil.example/phish
      https://evil.example/phish
    ].each do |value|
      get recording_studio_messages.my_messages_path(return_to: value)

      assert_response :success
      assert_select "nav.flat-pack-page-nav a[href=?][aria-label='Back']",
                    recording_studio_messages.message_centers_path
      refute_select "nav.flat-pack-page-nav a[href=?][aria-label='Back']", value
    end
  end

  test "a slash-backslash return_to is ignored" do
    sign_in @staff
    get recording_studio_messages.my_messages_path(return_to: "/\\evil"),
        headers: { "HTTP_REFERER" => "http://other.example/" }

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label='Back']",
                  recording_studio_messages.message_centers_path
  end

  test "a mount inbox uses the same back rules" do
    sign_in @staff
    get recording_studio_messages.message_groups_path(mount_id: @mount.id),
        headers: { "HTTP_REFERER" => referer("/") }

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href='/'][aria-label='Back']"
    assert_select "nav.flat-pack-page-nav a[aria-label='Close']", count: 0
  end

  test "return_to wins over referer" do
    sign_in @staff
    get recording_studio_messages.my_messages_path(return_to: "/inbox"),
        headers: { "HTTP_REFERER" => referer("/") }

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href='/inbox'][aria-label='Back']"
  end

  test "switching centers on the picker does not make my messages back to itself" do
    sign_in @staff
    picker = recording_studio_messages.message_centers_path(center: "inbox")
    get recording_studio_messages.my_messages_path,
        headers: { "HTTP_REFERER" => referer(picker) }

    assert_response :success
    assert_select "nav.flat-pack-page-nav a[href=?][aria-label='Back']", picker
    refute_select "nav.flat-pack-page-nav a[href=?][aria-label='Back']",
                  recording_studio_messages.my_messages_path
  end

  private

  def referer(path)
    host = integration_session.host.presence || "www.example.com"
    "http://#{host}#{path}"
  end
end
