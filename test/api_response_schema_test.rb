# frozen_string_literal: true

require "test_helper"
require "recording_studio_api"

class ApiResponseSchemaTest < Minitest::Test
  def test_every_catalog_action_has_a_200_schema
    catalog = RecordingStudioMessages::Api::Catalog::ACTIONS.keys
    schemas = RecordingStudioMessages::Api::ResponseSchemas::SCHEMAS.keys

    assert_equal catalog.sort, schemas.sort
  end

  def test_support_press_center_and_my_messages_declare_a_200_json_schema
    placements.each do |at, preset_name, mount|
      preset = RecordingStudioMessages::Api::Presets.fetch(preset_name)
      RecordingStudioMessages::Api.place(api: :public, at:, mount:, preset: preset_name)
      preset.actions.each do |action|
        endpoint = RecordingStudioApi.registered_endpoint(endpoint_name(at, preset, action))
        schema = schema_for(endpoint)
        assert_equal "object", schema.fetch(:type), action
        assert_equal true, schema.fetch(:additionalProperties), action
        assert_predicate schema.fetch(:properties), :any?, action
        items = schema.dig(:properties, :records, :items)
        assert_equal true, items.fetch(:additionalProperties), action if items
      end
    end
  end

  private

  def placements
    [
      [unique_at, :support, -> {}],
      [unique_at, :press_center, { recordable_type: "Mailbox", key: :inbox }],
      [:my_messages, :my_messages, nil]
    ]
  end

  def endpoint_name(at, preset, action)
    suffix = preset.names.fetch(action)
    return suffix.to_s if preset.respond_to?(:exact_names) && preset.exact_names

    "#{at}_#{suffix}"
  end

  def schema_for(endpoint)
    endpoint.openapi.fetch(:responses).fetch(:"200").dig(:content, :"application/json", :schema)
  end

  def unique_at
    "t#{SecureRandom.hex(4)}"
  end
end
