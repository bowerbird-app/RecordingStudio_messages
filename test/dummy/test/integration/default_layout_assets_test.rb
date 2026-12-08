# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"

class DefaultLayoutAssetsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "Users login reaches the home default layout with Flatpack chrome" do
    user = User.find_or_create_by!(email: "layout-assets@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
      record.confirmed_at = Time.current
    end
    user.update_column(:confirmed_at, Time.current) if user.confirmed_at.nil?

    post user_session_path, params: {
      user: { email: user.email, password: "Password123!" }
    }
    follow_redirect!

    assert_response :success
    assert_select "html[data-theme='rounded']", count: 1
    assert_select "body[data-recording-studio-default-layout='true']", count: 1
    assert_select "h1", text: "Dummy host"
    assert_select "a[href=?]", staff_message_center_path, text: "Staff message center"
    assert_select "a[href=?]", inbox_path, text: "Inbox"
    assert_includes response.body, "flat-pack-page-nav"
    assert_includes response.body, "flat_pack/application"
    assert_includes response.body, "flat_pack/variables"
    assert_includes response.body, 'document.documentElement.setAttribute("data-theme", "rounded")'
    assert_includes response.body, "/assets/tailwind"
    assert_includes response.body, "@hotwired/turbo-rails"
    refute_includes response.body, "dummy_page_nav"
    refute_includes response.body, "Sign out"
  end

  test "home links to the site inbox public contact form" do
    load Rails.root.join("db/seeds.rb").to_s
    sign_in User.find_by!(email: "admin@admin.com")

    get root_path

    mount = DummyCatalog.inbox_mount_recording
    frame_id = "public_contact_#{mount.id}"
    modal_href = recording_studio_messages.public_contact_path(mount_id: mount.id, presentation: "modal")
    assert_response :success
    assert_select "a[href=?][data-turbo-frame=?]", modal_href, frame_id, text: "Contact"
    frame = Nokogiri::HTML(response.body).at_css(%(turbo-frame[id="#{frame_id}"]))
    assert_equal modal_href, frame["src"]
    assert_nil frame["loading"]
    assert_select "[id=?][data-controller=?]", "public-contact-#{mount.id}", "flat-pack--modal"
    assert_includes response.body, "turbo:before-cache"
    assert_includes response.body, "title.hidden = false"
    assert_includes response.body, "turbo:frame-load"
    assert_includes response.body, "heading.hidden"
    refute_includes response.body, "flatPackModalLockCount"
    refute_includes response.body, 'modal.classList.add("hidden")'
    refute_includes response.body, "document.body.style.overflow"
    assert_includes response.body, "data-public-contact-step='verify'"
    assert_includes response.body, 'frameId !== "public_contact"'
    assert_includes response.body, 'indexOf("public_contact_")'
    assert_select "turbo-frame[id=?]", frame_id
    assert_select "turbo-frame#public_contact", count: 0
  end

  test "tailwind build includes Flatpack alert and page-nav utilities" do
    css = Rails.root.join("app/assets/builds/tailwind.css").read

    assert_includes css, "alert-success-background-color"
    assert_includes css, "alert-danger-background-color"

    # Secondary and ghost button chrome live in Flatpack application CSS
    # (not Tailwind arbitrary classes) as of flat_pack v0.1.331.
    flatpack_css = Rails.application.assets.load_path.find("flat_pack/application.css").compiled_content
    assert_includes flatpack_css, "--button-secondary-background-color"
    assert_includes flatpack_css, "--button-ghost-background-color"
  end

  test "tailwind build includes utilities that only mounted engine screens use" do
    css = Rails.root.join("app/assets/builds/tailwind.css").read

    assert_includes css, ".pt-16"
    assert_includes css, "height:calc(100dvh - 15.5rem)"
    assert_includes css, ".min-h-dvh"
    assert_includes css, ".gap-\\[var\\(--stack-gap-lg\\)\\]{gap:var(--stack-gap-lg)}"
    assert_includes css, ".mb-\\[var\\(--stack-gap-lg\\)\\]{margin-bottom:var(--stack-gap-lg)}"
    assert_includes css, ".rounded-\\[var\\(--chat-message-radius\\)\\]"
    assert_includes css, ".px-\\[var\\(--chat-message-padding-x\\)\\]"
    assert_includes css, ".py-\\[var\\(--chat-message-padding-y\\)\\]"
  end

  test "Users profile screens render in the core default layout" do
    user = User.find_or_create_by!(email: "profile-layout@example.com") do |record|
      record.password = "Password123!"
      record.password_confirmation = "Password123!"
      record.confirmed_at = Time.current
    end
    user.update_column(:confirmed_at, Time.current) if user.confirmed_at.nil?
    Current.actor = user
    RecordingStudioUser.record_profile!(user, first_name: "Pat", last_name: "Profile", time_zone: "UTC")

    sign_in user
    get "/recording_studio_users/profile"

    assert_response :success
    assert_select "body[data-recording-studio-default-layout='true']", count: 1
    assert_select "nav.flat-pack-page-nav", count: 1
    assert_select "main", minimum: 1
    assert_select "main.min-h-dvh.items-center.justify-center", count: 0
    assert_select "main.max-w-md", count: 0
  ensure
    Current.actor = nil
  end

  test "Flatpack application imports resolve without asset 404s" do
    application_css = Rails.application.assets.load_path.find("flat_pack/application.css").compiled_content

    %w[variables rich_text content_editor inline_edit].each do |stylesheet|
      assert_match %r{@import url\("/assets/flat_pack/#{stylesheet}-[a-f0-9]+\.css"\);}, application_css
    end
    refute_includes application_css, '@import "flat_pack/'
  end

  test "Users gem sign in uses the configured layout and loads Flatpack assets" do
    get new_user_session_path

    assert_response :success
    assert_includes response.body, "data-recording-studio-default-layout"
    assert_select "html[data-theme='rounded']", count: 1
    assert_select "h2", text: "Welcome back"
    assert_select "input[type='email'][name='user[email]']"
    assert_select "button[type='submit']", text: "Continue with email"
    if dummy_master_key_available?
      assert_select "button[type='submit']", text: "Continue with Google"
    else
      refute_includes response.body, "Continue with Google"
    end
    refute_includes response.body, "Continue with Microsoft"
    refute_includes response.body, "Continue with Apple"
    refute_includes response.body, "Continue with LinkedIn"
    refute_includes response.body, "Continue with Instagram"
    assert_includes response.body, "/assets/tailwind"
    assert_includes response.body, "@hotwired/turbo-rails"
    assert_includes response.body, "importmap"
    assert_select "link[href*='flat_pack/variables']"
    assert_select "link[href*='flat_pack/rich_text']"
    assert_select "link[href*='flat_pack/application']"
    assert_select "form[action='/users/sign_in']"
    assert_select "div.flex.min-h-dvh.items-center.justify-center", count: 1
    assert_select "main.max-w-md", count: 0
    assert_includes response.body, "max-w-sm"
    refute_includes response.body, "Default: admin@admin.com / Password"
    refute_includes response.body, "FlatPack::Card::Component"
  end

  private

  def dummy_master_key_available?
    ENV["RAILS_MASTER_KEY"].to_s.strip.present? || File.exist?(Rails.root.join("config/master.key"))
  end
end
