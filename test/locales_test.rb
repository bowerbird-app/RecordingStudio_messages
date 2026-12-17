# frozen_string_literal: true

require "test_helper"
require "recording_studio_notifications/test_helpers"
require "yaml"
require_relative "../app/helpers/recording_studio_messages/copy_helper"
require_relative "../app/helpers/recording_studio_messages/panel_helper"
require_relative "../app/helpers/recording_studio_messages/public_contact_helper"

class LocalesTest < Minitest::Test
  include RecordingStudioNotifications::TestHelpers

  Copy = RecordingStudioMessages::Copy

  def test_engine_ships_only_english_locale_files
    files = Dir[File.join(engine_locales_dir, "*")].map { |path| File.basename(path) }

    assert_equal ["en.yml"], files.sort
  end

  def test_dummy_french_covers_every_engine_english_key
    english = flatten_keys(locale_tree(File.join(engine_locales_dir, "en.yml"), "en"))
    french = flatten_keys(locale_tree(File.join(dummy_locales_dir, "fr.yml"), "fr"))
    missing = english - french
    extra = french - english

    assert_empty missing, "dummy fr.yml is missing keys present in engine en.yml: #{missing.join(', ')}"
    assert_empty extra, "dummy fr.yml has keys that are not in engine en.yml: #{extra.join(', ')}"
  end

  def test_english_default_copy_is_unchanged
    I18n.with_locale(:en) do
      assert_equal "Contact", Copy.t("contact.title")
      assert_equal "Send message", Copy.t("contact.submit")
      assert_equal "Verify it's you", Copy.t("contact.verify_title")
      assert_equal "Message sent", Copy.t("contact.sent_title")
      assert_equal "Write a message", Copy.t("composer.placeholder")
      assert_equal "Nothing here yet. Write the first line.", Copy.t("inbox.empty_thread")
      assert_equal "My messages", Copy.t("inbox.my_title")
      assert_equal "Back", Copy.t("page_nav.back")
      assert_equal "Home", Copy.t("page_nav.home")
      assert_equal "Older conversations", Copy.t("inbox.older")
      assert_equal "Show unread only", Copy.t("inbox.filter_unread_only")
      assert_equal "Show all", Copy.t("inbox.filter_show_all")
      assert_equal "Seen by Ada and Casey", Copy.t("panel.seen_by", count: 2, names: "Ada and Casey")
      assert_equal "Conversation name", Copy.t("panel.title_label")
      assert_equal "Give this conversation a name.", Copy.t("errors.enter_title")
      assert_equal "Sent.", Copy.t("flashes.sent")
      assert_equal "Enter your name.", Copy.t("errors.enter_name")
      assert_equal "We couldn't send your verification code. Please try again.", Copy.t("errors.send_code")
      assert_equal "Powered by Quiet Crop", Copy.t("contact.powered_by", name: "Quiet Crop")
    end
  end

  def test_my_messages_empty_state_copy
    I18n.with_locale(:en) do
      assert_equal "No messages", Copy.t("inbox.empty")
      assert_equal "No unread messages right now", Copy.t("inbox.empty_unread")
      assert_equal(
        "They show up when you contact a site, when someone contacts you, " \
        "or when someone starts a conversation with you.",
        Copy.t("inbox.empty_hint")
      )
    end
  end

  def test_plural_notice_and_preference_copy
    I18n.with_locale(:en) do
      assert_equal "1 unread", Copy.t("inbox_card.unread", count: 1)
      assert_equal "4 unread", Copy.t("inbox_card.unread", count: 4)
      assert_equal "Ada isn't on this list.", Copy.t("errors.unknown_recipient", count: 1, names: "Ada")
      assert_equal "Ada and Casey aren't on this list.",
                   Copy.t("errors.unknown_recipient", count: 2, names: "Ada and Casey")
      assert_equal "New message", Copy.t("notices.title")
      assert_equal "Hello there", Copy.t("notices.body", body: "Hello there")
      assert_equal "Root filing", Copy.t("notices.staff_body", conversation: "Root filing")
      assert_equal "Message received", Copy.t("notifications.message_received.label")
      assert_equal "A new message arrived in a conversation you can see.",
                   Copy.t("notifications.message_received.description")
      assert_equal "Sent when someone sends a message in a conversation you can open.",
                   Copy.t("notifications.message_received.trigger")
      assert_equal "Your messages", Copy.t("notifications.message_received_personal.label")
      assert_equal "A new message in a conversation you're in.",
                   Copy.t("notifications.message_received_personal.description")
      assert_equal "Team inbox", Copy.t("notifications.message_received_staff.label")
    end
  end

  def test_unused_otp_keys_are_gone
    removed = %w[
      contact.code contact.next contact.resend contact.verify_intro
      errors.already_sent errors.code_mismatch flashes.code_resent
    ]
    english = flatten_keys(locale_tree(File.join(engine_locales_dir, "en.yml"), "en"))

    removed.each do |key|
      refute_includes english, key
      refute I18n.exists?("recording_studio.messages.#{key}")
    end
  end

  def test_component_text_overrides_win_including_nil
    assert_equal "Contact", Copy.value(Copy::UNSET, "contact.title")
    assert_equal "Write to us", Copy.value("Write to us", "contact.title")
    assert_nil Copy.value(nil, "contact.title")
  end

  def test_public_contact_helper_arguments_override_locale_defaults
    helper = PublicContactHelperHost.new
    locals = helper.public_contact_form(Object.new, title: "Write to us", submit_label: "Ship it", heading: true)

    assert_equal "Write to us", locals[:title]
    assert_equal "Ship it", locals[:submit_label]

    defaults = helper.public_contact_form(Object.new, heading: true)
    assert_equal "Contact", defaults[:title]
    assert_equal "Send message", defaults[:submit_label]
  end

  def test_host_translation_overrides_english
    I18n.backend.store_translations(:en, acme_title)
    assert_equal "Write to us", Copy.t("contact.title")
  ensure
    I18n.backend.store_translations(:en, default_title)
  end

  def test_names_use_locale_connectors_and_plural_keys
    seen = SeenLabelHost.new
    people = [named("Ada"), named("Casey"), named("Drew")]

    assert_equal "Seen by Ada", seen.message_seen_label([named("Ada")])
    assert_equal "Seen by Ada, Casey, and Drew", seen.message_seen_label(people)

    one = assert_raises(RecordingStudioMessages::Error) do
      RecordingStudioMessages::Contacts.unknown_recipient!(%w[Ada Ada])
    end
    many = assert_raises(RecordingStudioMessages::Error) do
      RecordingStudioMessages::Contacts.unknown_recipient!(%w[Ada Casey Drew])
    end

    assert_equal "Ada isn't on this list.", one.message
    assert_equal "Ada, Casey, and Drew aren't on this list.", many.message
  end

  def test_french_names_use_french_connectors_and_plural_copy
    load_dummy_french
    seen = SeenLabelHost.new

    I18n.with_locale(:fr) do
      assert_equal "Vu par Ada et Casey", seen.message_seen_label([named("Ada"), named("Casey")])
      assert_equal "Vu par Ada, Casey et Drew", seen.message_seen_label(
        [named("Ada"), named("Casey"), named("Drew")]
      )
      assert_equal "1 non lue", Copy.t("inbox_card.unread", count: 1)
      assert_equal "3 non lues", Copy.t("inbox_card.unread", count: 3)

      error = assert_raises(RecordingStudioMessages::Error) do
        RecordingStudioMessages::Contacts.unknown_recipient!(%w[Ada Casey])
      end
      assert_equal "Ada et Casey ne sont pas sur la liste.", error.message
      received = RecordingStudioMessages.message_received_type_options
      personal = RecordingStudioMessages.personal_type_options
      assert_equal "Message reçu", I18n.t(received[:label_key])
      assert_equal "Vos messages", I18n.t(personal[:label_key])
      assert_equal "Nouveau message", I18n.t(received[:title_key])
      assert_equal "The proof is ready.", I18n.t(received[:body_key], body: "The proof is ready.")
    end
  end

  def test_notification_types_resolve_in_english
    received = RecordingStudioMessages.message_received_type_options
    personal = RecordingStudioMessages.personal_type_options
    staff = RecordingStudioMessages.staff_type_options
    assert_equal %i[in_app email push], received[:available_channels]
    assert_equal [:in_app], received[:default_channels]
    assert_equal %i[in_app email push], personal[:available_channels]
    assert_equal RecordingStudioMessages.personal_default_channels, personal[:default_channels]
    assert_equal %i[in_app email push], staff[:available_channels]
    assert_equal [:in_app], staff[:default_channels]
    assert_equal "recording_studio.messages.notices.title", received[:title_key]
    assert_equal "recording_studio.messages.notices.body", received[:body_key]
    assert_equal %i[conversation body], received[:params]
    assert_equal "recording_studio.messages.notices.title", personal[:title_key]
    assert_equal "recording_studio.messages.notices.staff_body", staff[:body_key]
    assert_equal %i[conversation], staff[:params]
    refute received.key?(:label)
    refute personal.key?(:description)

    RecordingStudioMessages.register_message_received_type!
    RecordingStudioMessages.register_message_received_staff_type!
    RecordingStudioMessages.register_message_received_personal_type!

    assert_notification_types_valid(
      types: %i[message_received message_received_personal message_received_staff],
      locales: [:en]
    )
  end

  def test_message_center_config_strings_ignore_locale
    load_dummy_french
    configuration = RecordingStudioMessages.configuration
    previous = configuration.message_center_title
    french_title = { recording_studio: { messages: { message_centers: { title: "Centre" } } } }
    I18n.backend.store_translations(:fr, french_title)
    configuration.message_center_title = "Notes"

    I18n.with_locale(:fr) do
      assert_equal "Notes", RecordingStudioMessages.message_center_title
    end

    configuration.message_center_title = nil
    I18n.with_locale(:fr) do
      assert_equal "Centre", RecordingStudioMessages.message_center_title
    end
    I18n.with_locale(:en) do
      assert_equal "Messages", RecordingStudioMessages.message_center_title
    end
  ensure
    configuration.message_center_title = previous if configuration
    restored = { recording_studio: { messages: { message_centers: { title: "Messages" } } } }
    I18n.backend.store_translations(:fr, restored)
  end

  def test_default_submit_matches_only_the_locale_string
    helper = PublicContactHelperHost.new

    assert helper.default_contact_submit?(nil)
    assert helper.default_contact_submit?("Send message")
    refute helper.default_contact_submit?("Ship it")
    refute RecordingStudioMessages::PublicContactHelper.const_defined?(:DEFAULT_TITLE)
    refute RecordingStudioMessages::PublicContactHelper.const_defined?(:DEFAULT_SUBMIT)

    load_dummy_french
    I18n.with_locale(:fr) do
      assert helper.default_contact_submit?("Envoyer")
      refute helper.default_contact_submit?("Send message")
    end
  end

  def test_gemspec_does_not_depend_on_internationalization
    gemspec = File.read(File.expand_path("../recording_studio_messages.gemspec", __dir__))

    refute_includes gemspec, "recording_studio_internationalization"
    refute_includes gemspec, "RecordingStudio_Internationalization"
  end

  private

  def engine_locales_dir
    File.expand_path("../config/locales", __dir__)
  end

  def dummy_locales_dir
    File.expand_path("dummy/config/locales", __dir__)
  end

  def locale_tree(path, locale)
    yaml = YAML.safe_load_file(path, aliases: true)
    yaml.fetch(locale).fetch("recording_studio").fetch("messages")
  end

  def flatten_keys(hash, prefix = [])
    hash.flat_map do |key, value|
      path = prefix + [key.to_s]
      value.is_a?(Hash) ? flatten_keys(value, path) : [path.join(".")]
    end
  end

  def acme_title
    { recording_studio: { messages: { contact: { title: "Write to us" } } } }
  end

  def default_title
    { recording_studio: { messages: { contact: { title: "Contact" } } } }
  end

  def load_dummy_french
    return if defined?(@french_loaded) && @french_loaded

    I18n.available_locales = Array(I18n.available_locales) | [:fr]
    data = YAML.safe_load_file(File.join(dummy_locales_dir, "fr.yml"), aliases: true)
    I18n.backend.store_translations(:fr, data.fetch("fr"))
    @french_loaded = true
  end

  def named(name)
    Struct.new(:name).new(name)
  end
end

class SeenLabelHost
  include RecordingStudioMessages::PanelHelper
end

class PublicContactHelperHost
  include RecordingStudioMessages::PublicContactHelper

  def params
    {}
  end

  def render(_partial, **locals)
    locals
  end
end
