# frozen_string_literal: true

module RecordingStudioMessages
  module PublicContactMcpHelper
    include CopyHelper

    MCP_RESULT = "local"
    MCP_RECORD = "$record"

    def public_contact_mcp_form(
      mcp_form:, mcp_record_id_key:, mcp_form_class: nil, mcp_label_class: nil, title: nil, submit_label: nil
    )
      render "recording_studio_messages/public_contacts/form",
             title: title.presence || Copy.t("contact.title"),
             submit_label: submit_label.presence || Copy.t("contact.submit"),
             **public_contact_mcp_locals(mcp_form:, mcp_record_id_key:, mcp_form_class:, mcp_label_class:)
    end

    def public_contact_mcp_form_options(form:, form_class: nil)
      html = { hidden: true, data: { mcp_form: form, mcp_result: MCP_RESULT } }
      html[:class] = form_class if form_class.present?
      { local: true, authenticity_token: false, html: html }
    end

    def public_contact_mcp_fields(record_id_key:, label_class: nil)
      safe_join([
                  public_contact_mcp_label(record_id_key, label_class),
                  hidden_field_tag(:id, mcp_record_value(record_id_key), data: { mcp_field: "id" }),
                  hidden_field_tag(PublicContact::TagToken::PARAM, mcp_record_value("tag_token"),
                                   data: { mcp_field: "tag_token" })
                ])
    end

    def public_contact_mcp_label(record_id_key, label_class)
      options = { data: { mcp_text: record_id_key } }
      options[:class] = label_class if label_class.present?
      tag.span("", **options)
    end

    def mcp_record_value(name)
      "#{MCP_RECORD}.#{name}"
    end

    private

    def public_contact_mcp_locals(mcp_form:, mcp_record_id_key:, mcp_form_class: nil, mcp_label_class: nil)
      {
        mcp: true,
        mcp_form: mcp_form.to_s,
        mcp_record_id_key: mcp_record_id_key.to_s,
        mcp_form_class: mcp_form_class.presence,
        mcp_label_class: mcp_label_class.presence
      }
    end
  end
end
