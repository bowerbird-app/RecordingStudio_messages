# frozen_string_literal: true

require "test_helper"

class PublicContactMcpFormTest < ActionDispatch::IntegrationTest
  FORM_PARTIAL = "recording_studio_messages/public_contacts/_form.html.erb"
  WEB_FIXTURE = Rails.root.join("test/fixtures/public_contact_form_web.html")

  setup do
    load Rails.root.join("db/seeds.rb").to_s
    @mount = DummyCatalog.inbox_mount_recording
  end

  test "web public contact form html matches the 0.56.0 snapshot" do
    html = render_contact_form

    assert_equal File.read(WEB_FIXTURE), normalize_contact_form(html)
    refute_includes html, "data-mcp-"
    refute_includes html, "$record."
    refute_includes html, "contact_press_center"
    assert_includes rendered_partials(mcp: false), FORM_PARTIAL
  end

  test "mcp public contact form is the same partial with presskits tool tags" do
    html = nil
    partials = rendered_partials(mcp: true) { html = render_contact_form(mcp: true) }

    assert_includes partials, FORM_PARTIAL
    assert_mcp_contact_tags(html)
  end

  test "mcp form renders with no mount" do
    html = HomeController.render(
      inline: "<%= public_contact_form(nil, mcp: true) %>",
      layout: false
    )

    assert_mcp_contact_tags(html)
    refute_includes html, "mount_id"
  end

  test "omitting mcp and passing mcp false render the same html" do
    omitted = normalize_contact_form(render_contact_form)
    explicit = normalize_contact_form(render_contact_form(mcp: false))

    assert_equal omitted, explicit
  end

  private

  def render_contact_form(mcp: nil)
    assigns = { mount: @mount }
    inline = if mcp.nil?
      "<%= public_contact_form(@mount) %>"
    else
      "<%= public_contact_form(@mount, mcp: #{mcp.inspect}) %>"
    end
    HomeController.render(inline: inline, assigns: assigns, layout: false)
  end

  def rendered_partials(mcp: nil)
    identifiers = []
    callback = lambda do |_name, _started, _finished, _unique_id, payload|
      identifiers << payload[:identifier].to_s
    end
    ActiveSupport::Notifications.subscribed(callback, "render_partial.action_view") do
      block_given? ? yield : render_contact_form(mcp: mcp)
    end
    identifiers.map { |path| path.split("/app/views/").last }
  end

  def assert_mcp_contact_tags(html)
    assert_includes html, %(data-mcp-form="contact_press_center")
    assert_includes html, %(data-mcp-result="local")
    assert_includes html, %(data-mcp-text="press_center_id")
    assert_includes html, %(data-mcp-field="id")
    assert_includes html, %(data-mcp-field="tag_token")
    assert_includes html, %(data-mcp-field="body")
    assert_includes html, %(name="id")
    assert_includes html, %(value="$record.press_center_id")
    assert_includes html, %(name="tag_token")
    assert_includes html, %(value="$record.tag_token")
    assert_includes html, %(name="body")
    refute_includes html, "data-mcp-skip"
    refute_includes html, 'name="authenticity_token"'
    refute_includes html, 'name="name"'
    refute_includes html, 'name="email"'
    assert_includes html, "hidden"
    assert_includes html, 'action="#"'
  end

  def normalize_contact_form(html)
    html.gsub(/<!--.*?-->/m, "")
        .gsub(/mount_id=[0-9a-f-]+/i, "mount_id=MOUNT")
        .gsub(/(name|email|body)_[0-9a-f]+/, "\\1_ID")
        .gsub(
          /(<input[^>]*name="authenticity_token"[^>]*value=")[^"]*(")/,
          "\\1TOKEN\\2"
        ).gsub(
          /(<input[^>]*value=")[^"]*("[^>]*name="authenticity_token")/,
          "\\1TOKEN\\2"
        )
  end
end
