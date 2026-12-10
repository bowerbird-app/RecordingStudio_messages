# frozen_string_literal: true

require "test_helper"

class IsolatedMcpContactController < ActionController::Metal
  include AbstractController::Rendering
  include AbstractController::Helpers
  include ActionController::Helpers
  include ActionView::Rendering
  include ActionView::Layouts
  include RecordingStudioMessages::PublicContactHelper

  helper RecordingStudioMessages::PublicContactHelper
  helper RecordingStudioMessages::CopyHelper
  append_view_path ActionController::Base.view_paths

  def self.render(...)
    ActionController::Renderer.for(self).render(...)
  end
end

class PublicContactMcpFormTest < ActionDispatch::IntegrationTest
  FORM_PARTIAL = "recording_studio_messages/public_contacts/_form.html.erb"
  WEB_FIXTURE = Rails.root.join("test/fixtures/public_contact_form_web.html")
  MCP_FIXTURE = Rails.root.join("test/fixtures/public_contact_form_mcp.html")
  MCP_FORM = "host_contact"
  MCP_RECORD_ID_KEY = "record_id"
  MCP_FORM_CLASS = "host-mcp-form"
  MCP_LABEL_CLASS = "host-mcp-label"

  setup do
    staff = User.create!(
      email: "mcp-form-#{SecureRandom.hex(8)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: "Mcp Form",
      confirmed_at: Time.current
    )
    workspace = Workspace.create!(name: "Mcp form #{SecureRandom.hex(4)}")
    root = RecordingStudio.create_root_recording!(workspace, actor: staff)
    Current.actor = staff
    RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: staff)
    mailbox = Mailbox.create!(name: "Mcp mailbox #{SecureRandom.hex(4)}")
    mailbox_recording = RecordingStudio.record!(
      action: "created",
      recordable: mailbox,
      root_recording: root,
      parent_recording: root,
      actor: staff
    ).recording
    @mount = mailbox_recording.ensure_message_mount("inbox", actor: staff)
  end

  test "web public contact form html matches the 0.56.0 snapshot" do
    html = render_contact_form

    assert_equal File.read(WEB_FIXTURE), normalize_contact_form(html)
    refute_includes html, "data-mcp-"
    refute_includes html, "$record."
    assert_includes rendered_partials, FORM_PARTIAL
  end

  test "mcp public contact form is the same partial with host mcp tags" do
    html = nil
    partials = rendered_partials { html = render_mcp_form }

    assert_includes partials, FORM_PARTIAL
    assert_mcp_contact_tags(html)
  end

  test "mcp form renders with no mount and no engine url helpers" do
    controller = IsolatedMcpContactController.new
    helpers = IsolatedMcpContactController.helpers
    %i[recording_studio_messages public_contact_path public_contact_url].each do |name|
      refute controller.respond_to?(name), "#{name} on isolated controller"
      refute helpers.respond_to?(name), "#{name} on isolated helpers"
    end

    html = IsolatedMcpContactController.render(
      inline: mcp_form_inline,
      layout: false
    )

    assert_mcp_contact_tags(html)
    assert_mcp_leaks_absent(html)
  end

  test "unknown public_contact_form keyword still raises on the web path" do
    error = assert_raises(ArgumentError) do
      HomeController.helpers.public_contact_form(@mount, typo: 1)
    end

    assert_match(/unknown keyword: :typo/, error.message)
  end

  test "mcp form keywords without mcp true raise ArgumentError" do
    error = assert_raises(ArgumentError) do
      HomeController.helpers.public_contact_form(@mount, mcp_form: MCP_FORM)
    end

    assert_match(/unknown keyword: :mcp_form/, error.message)
  end

  test "omitting mcp and passing mcp false render the same html" do
    omitted = normalize_contact_form(render_contact_form)
    explicit = normalize_contact_form(render_contact_form(mcp: false))

    assert_equal omitted, explicit
  end

  test "mcp public contact form html matches the fixture" do
    html = render_mcp_form

    assert_equal File.read(MCP_FIXTURE), normalize_contact_form(html)
    assert_mcp_leaks_absent(html)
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

  def render_mcp_form
    HomeController.render(inline: mcp_form_inline, layout: false)
  end

  def mcp_form_inline
    <<~ERB
      <%= public_contact_form(
            nil,
            mcp: true,
            mcp_form: #{MCP_FORM.inspect},
            mcp_record_id_key: #{MCP_RECORD_ID_KEY.inspect},
            mcp_form_class: #{MCP_FORM_CLASS.inspect},
            mcp_label_class: #{MCP_LABEL_CLASS.inspect}
          ) %>
    ERB
  end

  def rendered_partials
    identifiers = []
    callback = lambda do |_name, _started, _finished, _unique_id, payload|
      identifiers << payload[:identifier].to_s
    end
    ActiveSupport::Notifications.subscribed(callback, "render_partial.action_view") do
      block_given? ? yield : render_contact_form
    end
    identifiers.map { |path| path.split("/app/views/").last }
  end

  def assert_mcp_contact_tags(html)
    node = Nokogiri::HTML::Document.parse(html)
    key = MCP_RECORD_ID_KEY
    assert_select node, %(form[data-mcp-form][data-mcp-result="local"][action="#"][hidden])
    assert_select node, %(form[data-mcp-form="#{MCP_FORM}"].#{MCP_FORM_CLASS})
    assert_select node, %(span.#{MCP_LABEL_CLASS}[data-mcp-text="#{key}"])
    assert_select node, %(input[name="id"][value="$record.#{key}"][data-mcp-field="id"])
    assert_select node, %(input[name="tag_token"][value="$record.tag_token"][data-mcp-field="tag_token"])
    assert_select node, %(textarea[name="body"][data-mcp-field="body"])
    assert_select node, %(input[name="authenticity_token"]), count: 0
    assert_select node, %(input[name="name"]), count: 0
    assert_select node, %(input[name="email"]), count: 0
    assert_select node, %(input[name="source_token"]), count: 0
  end

  def assert_mcp_leaks_absent(html)
    refute_includes html, "source_token"
    refute_includes html, "mount_id"
    refute_includes html, "/recording_studio_messages"
    refute_match(/value="(?!\$record\.tag_token)[^"]*"/, html[/<input[^>]*name="tag_token"[^>]*>/].to_s)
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
