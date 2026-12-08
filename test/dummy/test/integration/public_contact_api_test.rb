# frozen_string_literal: true

require "test_helper"
require "devise/test/integration_helpers"
require_relative "../support/user_oauth_tokens"

class PublicContactApiTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveSupport::Testing::TimeHelpers
  include UserOauthTokens

  BASE = "/recording_studio_api/api/v1"
  RATE_LIMITED = "You've sent too many messages to this press center. Try again later."
  SIGN_IN = "Sign in to contact this press center."

  module MailboxPublication
    module_function

    def published
      @published ||= {}
    end

    def publish!(recording)
      published[recording.id.to_s] = true
    end

    def published?(recording)
      published[recording.id.to_s] == true
    end

    def install!
      return if RecordingStudioApi.public_target_check_for("Mailbox")

      RecordingStudioApi.register_public_target_check(
        "Mailbox",
        check: ->(recording) { published?(recording) }
      )
    end
  end

  setup do
    MailboxPublication.install!
    @previous_actor = Current.actor
    @owner = user("owner")
    @editor = user("editor")
    @journalist = user("journalist")
    Current.actor = @owner
    @workspace = owned_root(Workspace.create!(name: "Contact studio #{SecureRandom.hex(3)}"), actor: @owner)
    @desk = mailbox_on(@workspace, @owner)
    @inbox = @desk.ensure_message_mount("inbox", actor: @owner)
    @existing = RecordingStudioMessages.create_group(@inbox, title: "Already open", actor: @owner)
    @editor_access = grant!(@workspace, @editor, :edit, manager: @owner)
    @editor_token, @editor_client = issue_token(@editor_access, manager: @owner)
    @editor_user_token = issue_user_oauth_token(
      person: @editor, access_recording: @editor_access, api_client: @editor_client
    )
    Current.actor = @journalist
    @newsroom = owned_root(Workspace.create!(name: "Newsroom #{SecureRandom.hex(3)}"), actor: @journalist)
    @journalist_access = RecordingStudioAccessible.access_recordings_for_actor(
      recording: @newsroom, actor: @journalist
    ).first
    @journalist_token, @journalist_client = issue_token(@journalist_access, manager: @journalist)
    @journalist_user_token = issue_user_oauth_token(
      person: @journalist, access_recording: @journalist_access, api_client: @journalist_client
    )
    Current.actor = @owner
  end

  teardown do
    clear_user_oauth_tokens!
    Current.actor = @previous_actor
    RecordingStudioUser.config.otp_enabled = @otp_was unless @otp_was.nil?
  end

  test "a signed-in caller creates a conversation and a message" do
    token = RecordingStudioMessages::PublicContact::TagToken.generate(
      mount: @inbox, tags: { "desk" => @inbox }
    )

    body = nil
    assert_no_difference -> { RecordingStudioMessages::PublicContactIntent.count } do
      body = call(:post, contact_path(@desk), @editor_user_token, body: "The quieter crop is in.", tag_token: token)
    end

    assert_response :success, response.body
    conversation = body.fetch("conversation")
    message = body.fetch("message")
    assert_equal %w[conversation message], body.keys.sort
    assert_equal %w[created_at id parent_id root_id title type], conversation.keys.sort
    assert_equal %w[body created_at id parent_id root_id type], message.keys.sort
    assert_equal "MessageGroup", conversation.fetch("type")
    assert_equal "Message", message.fetch("type")
    assert_equal @inbox.id, conversation.fetch("parent_id")
    assert_equal @workspace.id, conversation.fetch("root_id")
    assert_equal conversation.fetch("id"), message.fetch("parent_id")
    assert_equal "The quieter crop is in.", message.fetch("body")
    assert_match(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/, conversation.fetch("created_at"))

    group = RecordingStudio::Recording.find(conversation.fetch("id"))
    actor = group.events.where(action: "created").order(:created_at).first.actor
    assert_equal @editor, actor
    tag = RecordingStudioMessages::MessageGroupTag.find_by!(message_group_recording_id: group.id, key: "desk")
    assert_equal @inbox.id, tag.tagged_recording_id
    assert_equal 1, sends_for(@inbox)
  end

  test "a signed-out caller is refused" do
    assert_no_difference -> { RecordingStudioMessages::Message.count } do
      assert_no_difference -> { RecordingStudioMessages::PublicContactIntent.count } do
        post "#{BASE}#{contact_path(@desk)}", params: { body: "No token" }, as: :json
      end
    end

    assert_response :unauthorized
    assert_equal "authentication_failed", JSON.parse(response.body).dig("error", "code")
  end

  test "a grant with no actor is refused and does not email a code" do
    credential = Struct.new(:oauth_authorization).new(Object.new)
    grant = RecordingStudioApi::AccessGrant.new(
      api_client: nil,
      credential: credential,
      access_recording: @editor_access,
      root_recording: @workspace,
      authorized_by: nil
    )
    assert_nil grant.actor
    context = RecordingStudioApi::RegisteredEndpointContext.new(
      api_client: nil,
      credential: credential,
      access_recording: @editor_access,
      access_grant: grant,
      root_recording: @workspace,
      params: { body: "Should not send", id: @desk.id },
      recording: @desk
    )

    error = nil
    assert_no_difference -> { RecordingStudioMessages::Message.count } do
      assert_no_difference -> { RecordingStudioMessages::PublicContactIntent.count } do
        error = assert_raises(RecordingStudioApi::InvalidActionInputError) do
          RecordingStudioApi.registered_endpoint(:press_centers_contact).handler.call(context)
        end
      end
    end

    assert_equal SIGN_IN, error.message
  end

  test "a client-credentials token with no person is refused" do
    assert_no_difference -> { RecordingStudioMessages::Message.count } do
      assert_no_difference -> { RecordingStudioMessages::PublicContactIntent.count } do
        assert_no_difference -> { RecordingStudioMessages::PublicContactSend.count } do
          refused = call(:post, contact_path(@desk), @editor_token, body: "Machine key")
          assert_response :unprocessable_entity
          assert_equal "invalid_input", refused.dig("error", "code")
          assert_equal SIGN_IN, refused.dig("error", "message")
        end
      end
    end
  end

  test "a cross-workspace id returns the same 404 as a missing id" do
    hidden = call(:post, contact_path(@desk), @journalist_user_token, body: "Unpublished")
    missing = call(:post, "/press_centers/#{SecureRandom.uuid}/contact", @journalist_user_token, body: "Missing")
    wrong_type = call(:post, "/press_centers/#{@workspace.id}/contact", @journalist_user_token, body: "Wrong type")

    assert_not_found hidden
    assert_equal missing, hidden
    assert_equal hidden, wrong_type
    assert_equal RecordingStudioApi::HandlerGuard::MISSING, hidden.dig("error", "message")
    assert_equal 0, sends_for(@inbox)
  end

  test "a cross-workspace caller can contact a published parent and nothing else on it" do
    MailboxPublication.publish!(@desk)

    sent = call(:post, contact_path(@desk), @journalist_user_token, body: "From the other workspace")
    assert_response :success, response.body
    conversation_id = sent.fetch("conversation").fetch("id")
    assert_equal @workspace.id, sent.fetch("conversation").fetch("root_id")
    assert_equal @inbox.id, sent.fetch("conversation").fetch("parent_id")
    assert_equal "From the other workspace", sent.fetch("message").fetch("body")
    sender = RecordingStudio::Recording.find(conversation_id).events.where(action: "created").order(:created_at).first.actor
    assert_equal @journalist, sender

    listed = call(:get, "/press_centers/#{@desk.id}/conversations", @journalist_user_token)
    missing_list = call(:get, "/press_centers/#{SecureRandom.uuid}/conversations", @journalist_user_token)
    assert_response :not_found
    assert_equal missing_list, listed

    opened = call(:post, "/press_centers/#{@desk.id}/conversations", @journalist_user_token, body: "Do not open this")
    assert_response :not_found

    thread = call(
      :get, "/press_centers/#{@desk.id}/messages", @journalist_user_token, conversation_id: @existing.id
    )
    assert_response :not_found

    mine = call(:get, "/my_messages/conversations", @journalist_user_token)
    assert_response :success, response.body
    ids = mine.fetch("records").map { |row| row.fetch("id") }
    assert_includes ids, conversation_id
    refute_includes ids, @existing.id
  end

  test "a view-only caller from another workspace can contact a published press center" do
    token, visitor = view_only_visitor
    MailboxPublication.publish!(@desk)

    sent = call(:post, contact_path(@desk), token, body: "From a reader")

    assert_response :success, response.body
    assert_equal "From a reader", sent.fetch("message").fetch("body")
    sender = RecordingStudio::Recording.find(sent.fetch("conversation").fetch("id"))
    assert_equal visitor, sender.events.where(action: "created").order(:created_at).first.actor
  end

  test "view on contact does not open other conversations or existing groups" do
    token, = view_only_visitor
    MailboxPublication.publish!(@desk)
    sent = call(:post, contact_path(@desk), token, body: "A first note")
    assert_response :success, response.body
    opened = sent.fetch("conversation").fetch("id")

    listed = call(:get, "/press_centers/#{@desk.id}/conversations", token)
    assert_response :not_found
    thread = call(:get, "/press_centers/#{@desk.id}/messages", token, conversation_id: @existing.id)
    assert_response :not_found
    press_send = call(
      :post, "/press_centers/#{@desk.id}/send_message", token,
      conversation_id: @existing.id, body: "Do not send"
    )
    assert_response :not_found

    inbox_send = call(:post, "/my_messages/conversations/#{@existing.id}/send_message", token, body: "Do not send")
    assert_response :not_found
    own_reply = call(:post, "/my_messages/conversations/#{opened}/send_message", token, body: "A reply")
    assert_response :not_found

    reader = workspace_viewer_token
    limited = call(:post, "/my_messages/conversations/#{@existing.id}/send_message", reader, body: "Still view")
    assert_response :forbidden
    assert_equal "You only have view access, so you can't change this.", limited.dig("error", "message")
  end

  test "the fifth message succeeds and the sixth is refused for web and API" do
    4.times { |index| post_form("Web #{index}") }

    fifth = call(:post, contact_path(@desk), @editor_user_token, body: "Fifth from the API")
    assert_response :success, response.body
    assert_equal "Fifth from the API", fifth.fetch("message").fetch("body")
    assert_equal 5, sends_for(@inbox)

    sixth = call(:post, contact_path(@desk), @editor_user_token, body: "Sixth from the API")
    assert_response :unprocessable_entity
    assert_equal "invalid_input", sixth.dig("error", "code")
    assert_equal RATE_LIMITED, sixth.dig("error", "message")

    sign_in @editor
    post_form("Sixth from the form")
    assert_rate_limited_page
    assert_equal 5, sends_for(@inbox)
    assert_nil RecordingStudioMessages::Message.find_by(body: "Sixth from the API")
    assert_nil RecordingStudioMessages::Message.find_by(body: "Sixth from the form")
  end

  test "the window resets" do
    travel_to Time.zone.parse("2026-12-08 09:00:00 UTC") do
      5.times { |index| post_form("Hour #{index}") }
      assert_equal 5, sends_for(@inbox)

      post_form("Still this hour")
      assert_rate_limited_page

      travel 61.minutes
      post_form("Next hour")
      assert_redirected_to recording_studio_messages.public_contact_sent_path
      assert_equal 6, sends_for(@inbox)
    end
  end

  test "the cap is per mount" do
    5.times { |index| post_form("Full #{index}") }
    other_desk = mailbox_on(@workspace, @owner, name: "Other desk")
    other_inbox = other_desk.ensure_message_mount("inbox", actor: @owner)

    sent = call(:post, contact_path(other_desk), @editor_user_token, body: "Other mount")
    assert_response :success, response.body
    assert_equal "Other mount", sent.fetch("message").fetch("body")
    assert_equal 5, sends_for(@inbox)
    assert_equal 1, sends_for(other_inbox)
  end

  test "the rate limit config override works" do
    with_contact_config(public_contact_rate_limit: 1, public_contact_rate_window: 30.minutes) do
      travel_to Time.zone.parse("2026-12-08 12:00:00 UTC") do
        post_form("Configured first")
        assert_redirected_to recording_studio_messages.public_contact_sent_path

        post_form("Configured second")
        assert_rate_limited_page

        travel 31.minutes
        post_form("Configured window")
        assert_redirected_to recording_studio_messages.public_contact_sent_path
      end
    end

    assert_equal 5, RecordingStudioMessages.configuration.public_contact_rate_limit
    assert_equal 1.hour, RecordingStudioMessages.configuration.public_contact_rate_window
    fresh = mailbox_on(@workspace, @owner, name: "Fresh desk")
    fresh.ensure_message_mount("inbox", actor: @owner)
    sent = call(:post, contact_path(fresh), @editor_user_token, body: "Default limit is back")
    assert_response :success, response.body
    assert_equal "Default limit is back", sent.fetch("message").fetch("body")
  end

  test "replaying one intent does not count twice" do
    enable_codes!
    request = contact_request
    outcome = RecordingStudioMessages.begin_public_contact(
      mount_recording: @inbox,
      name: "Ada Lovelace",
      email: "replay-#{SecureRandom.hex(3)}@example.com",
      body: "Count me once",
      current_actor: nil,
      request: request,
      session: request.session
    )
    intent = outcome.intent
    assert_equal 0, sends_for(@inbox)

    ActiveRecord::Base.transaction do
      RecordingStudioMessages::PublicContactSend.claim!(mount: @inbox, intent: intent)
      RecordingStudioMessages::PublicContactSend.claim!(mount: @inbox, intent: intent)
    end
    assert_equal 1, sends_for(@inbox)

    verified = RecordingStudioUser.verify_otp!(
      challenge_id: intent.otp_challenge_id,
      code: otp_code_for(intent),
      purpose: RecordingStudioUser.otp_proof(intent.otp_challenge_id).purpose,
      session: request.session
    )
    assert verified.success?
    sender = User.find_by!(email: intent.email)
    group = RecordingStudioMessages.complete_public_contact(intent: intent, actor: sender, session: request.session)
    again = RecordingStudioMessages.complete_public_contact(
      intent: intent.reload, actor: sender, session: request.session
    )

    assert_equal group.id, again.id
    assert_equal 1, sends_for(@inbox)
    assert_equal 1, RecordingStudioMessages::Message.where(body: "Count me once").count
  end

  private

  def contact_path(parent)
    "/press_centers/#{parent.id}/contact"
  end

  def post_form(text)
    sign_in @editor
    post recording_studio_messages.public_contact_path(mount_id: @inbox.id), params: { body: text }
  end

  def assert_rate_limited_page
    assert_response :unprocessable_entity
    assert_includes CGI.unescapeHTML(response.body), RATE_LIMITED
  end

  def assert_not_found(body)
    assert_response :not_found
    assert_equal "not_found", body.dig("error", "code")
    assert_includes body.dig("error", "message"), RecordingStudioApi::HandlerGuard::MISSING
  end

  def sends_for(mount)
    RecordingStudioMessages::PublicContactSend.where(mount_recording_id: mount.id).count
  end

  def user(label)
    User.create!(
      email: "#{label}-#{SecureRandom.hex(4)}@example.com",
      password: "Password123!",
      password_confirmation: "Password123!",
      name: label.capitalize,
      confirmed_at: Time.current
    )
  end

  def owned_root(recordable, actor:)
    root = RecordingStudio.create_root_recording!(recordable, actor: actor)
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: root, actor: actor)
    raise result.error if result.failure?

    root
  end

  def mailbox_on(root, actor, name: "Press desk")
    mailbox = Mailbox.create!(name: "#{name} #{SecureRandom.hex(3)}")
    RecordingStudio.record!(
      action: "created",
      recordable: mailbox,
      root_recording: root,
      parent_recording: root,
      actor: actor
    ).recording
  end

  def grant!(recording, actor, role, manager:)
    result = RecordingStudioAccessible.grant_access(recording:, actor:, role:, manager_actor: manager)
    raise result.error if result.failure?

    result.value
  end

  def workspace_viewer_token
    viewer = user("desk-reader")
    access = grant!(@workspace, viewer, :view, manager: @owner)
    _machine_token, client = issue_token(access, manager: @owner)
    issue_user_oauth_token(person: viewer, access_recording: access, api_client: client)
  end

  def view_only_visitor
    host = user("host")
    visitor = user("visitor")
    Current.actor = host
    room = owned_root(Workspace.create!(name: "Reading room #{SecureRandom.hex(3)}"), actor: host)
    access = grant!(room, visitor, :view, manager: host)
    _machine_token, client = issue_token(access, manager: host)
    token = issue_user_oauth_token(person: visitor, access_recording: access, api_client: client)
    Current.actor = @owner
    [token, visitor]
  end

  def issue_token(access_recording, manager:)
    provision = RecordingStudioApi::Services::ProvisionApiClient.call(
      access_point_recording: access_recording.parent_recording || access_recording.root_recording,
      manager_actor: manager,
      role: access_recording.recordable.role,
      name: "Client #{SecureRandom.hex(3)}"
    )
    raise provision.error unless provision.success?

    issued = RecordingStudioApi::Services::IssueOauthAccessToken.call(
      grant_type: "client_credentials",
      client_id: provision.value.fetch(:credential).oauth_client_id,
      client_secret: provision.value.fetch(:token)
    )
    raise issued.error unless issued.success?

    [issued.value.fetch(:access_token), provision.value.fetch(:api_client)]
  end

  def call(method, path, token, params = {})
    send(method, "#{BASE}#{path}", params:, headers: {
      "Authorization" => "Bearer #{token}",
      "Accept" => "application/json"
    }, as: :json)
    response.media_type.to_s.include?("json") ? JSON.parse(response.body) : {}
  rescue JSON::ParserError
    {}
  end

  def with_contact_config(**values)
    config = RecordingStudioMessages.configuration
    previous = values.keys.to_h { |key| [key, config.public_send(key)] }
    values.each { |key, value| config.public_send("#{key}=", value) }
    yield
  ensure
    previous&.each { |key, value| config.public_send("#{key}=", value) }
  end

  def enable_codes!
    @otp_was = RecordingStudioUser.config.otp_enabled
    RecordingStudioUser.config.otp_enabled = true
    RecordingStudioUser::Engine.apply_otp_setup!(User)
    adapter = Object.new
    def adapter.deliver(notification:, delivery:)
      delivery.mark_delivered! if delivery.respond_to?(:mark_delivered!)
      notification
    end
    RecordingStudioNotifications.register_channel(:email, adapter)
    RecordingStudioNotifications.register_channel(:push, adapter)
  end

  def contact_request
    ActionDispatch::TestRequest.create.tap do |test_request|
      test_request.session = ActionController::TestSession.new
    end
  end

  def otp_code_for(intent)
    body = RecordingStudioUser.otp_message(intent.otp_challenge_id).fetch(:body)
    (body[/\d{3}-\d{3}/] || body[/\d{6}/]).delete("-")
  end
end
