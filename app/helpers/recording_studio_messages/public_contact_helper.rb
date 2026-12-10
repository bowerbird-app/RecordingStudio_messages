# frozen_string_literal: true

require_relative "public_contact_tag_helper"
require_relative "public_contact_source_helper"

module RecordingStudioMessages
  module PublicContactHelper
    include CopyHelper
    include PublicContactTagHelper
    include PublicContactSourceHelper

    FRAME_ID = "public_contact"
    FRAME_ID_PATTERN = /\Apublic_contact(?:_[0-9A-Za-z-]+)?\z/
    MODAL = "modal"
    MCP_FORM = "contact_press_center"
    MCP_RESULT = "local"
    MCP_RECORD = "$record"

    def public_contact_form(mount, title: nil, introduction: nil, submit_label: nil, heading: nil, tags: nil,
                            source: nil, mcp: false)
      render "recording_studio_messages/public_contacts/form",
             **public_contact_form_locals(mount, title:, introduction:, submit_label:, heading:, tags:, source:, mcp:)
    end

    def public_contact_form_locals(mount, title:, introduction:, submit_label:, heading:, tags:, source:, mcp:)
      {
        mount: mount,
        title: title.presence || Copy.t("contact.title"),
        introduction: introduction.presence || params[:introduction].presence,
        submit_label: submit_label.presence || params[:submit_label].presence || Copy.t("contact.submit"),
        heading: heading.nil? ? show_public_contact_heading? : heading,
        mcp: mcp
      }.merge(mcp ? {} : public_contact_form_tokens(mount, tags, source))
    end
    private :public_contact_form_locals

    def public_contact_form_tokens(mount, tags, source)
      { tag_token: contact_tag_token(mount, tags), source_token: contact_source_token(mount, source) }
    end
    private :public_contact_form_tokens

    def public_contact_modal(mount, title: nil, introduction: nil, submit_label: nil, tags: nil, source: nil)
      render "recording_studio_messages/public_contacts/modal",
             mount: mount,
             title: title.presence || Copy.t("contact.title"),
             introduction: introduction.presence,
             submit_label: submit_label.presence || Copy.t("contact.submit"),
             tag_token: contact_tag_token(mount, tags),
             source_token: contact_source_token(mount, source)
    end

    def public_contact_frame_id = FRAME_ID

    def public_contact_mount_frame_id(mount) = "#{FRAME_ID}_#{mount.id}"

    def public_contact_modal_frame(mount, introduction:, submit_label:, tag_token:, source_token:)
      turbo_frame_tag public_contact_mount_frame_id(mount),
                      src: public_contact_modal_src(mount, introduction:, submit_label:, tag_token:, source_token:)
    end

    def public_contact_requested_frame_id
      frame_id = request.headers["Turbo-Frame"].to_s
      modal_frame_request? ? frame_id : public_contact_frame_id
    end

    def modal_presentation?
      params[:presentation].to_s == MODAL
    end

    def modal_frame_request?
      modal_presentation? && public_contact_frame?(request.headers["Turbo-Frame"])
    end

    def public_contact_form_options(mcp: false)
      return mcp_form_options if mcp
      return { data: { turbo_frame: public_contact_requested_frame_id } } if modal_frame_request?

      { local: true, data: { turbo: false } }
    end

    def public_contact_mcp_fields
      token = PublicContact::TagToken::PARAM
      id_value = mcp_record_value("press_center_id")
      token_value = mcp_record_value("tag_token")
      safe_join([
                  tag.span("", data: { mcp_text: "press_center_id" }),
                  hidden_field_tag(:id, id_value, data: { mcp_field: "id" }),
                  hidden_field_tag(token, token_value, data: { mcp_field: "tag_token" })
                ])
    end

    def public_contact_modal_fields(introduction: params[:introduction], submit_label: params[:submit_label])
      return unless modal_presentation?

      safe_join([
        hidden_field_tag(:presentation, MODAL),
        hidden_introduction(introduction),
        hidden_submit_label(submit_label)
      ].compact)
    end

    def public_contact_actor
      warden = request.env["warden"]
      return unless warden.respond_to?(:authenticated?)
      return unless warden.authenticated?(:user)

      warden.user(:user)
    end

    def public_contact_powered_by(recording)
      PublicContact::SiteName.powered_by(recording)
    end

    def public_contact_submit_path(mount)
      contact_routes.public_contact_path(mount_id: mount.id)
    end

    def public_contact_typed(key)
      params[key].presence
    end

    def public_contact_input(key, **options)
      typed = public_contact_typed(key)
      options[:value] = typed if typed
      options
    end

    def default_contact_submit?(label)
      label.blank? || label == Copy.t("contact.submit")
    end

    def modal_display_params(introduction, submit_label)
      label = submit_label.presence
      label = nil if default_contact_submit?(label)
      { introduction: introduction.presence, submit_label: label }.compact
    end

    private

    def contact_routes
      respond_to?(:public_contact_path) ? self : recording_studio_messages
    end

    def public_contact_frame?(frame_id) = FRAME_ID_PATTERN.match?(frame_id.to_s)

    def show_public_contact_heading?
      !modal_frame_request?
    end

    def mcp_form_options
      {
        local: true,
        authenticity_token: false,
        html: {
          hidden: true,
          data: { mcp_form: MCP_FORM, mcp_result: MCP_RESULT }
        }
      }
    end

    def mcp_record_value(name)
      "#{MCP_RECORD}.#{name}"
    end

    def hidden_introduction(introduction)
      return if introduction.blank?

      hidden_field_tag(:introduction, introduction)
    end

    def hidden_submit_label(submit_label)
      return if default_contact_submit?(submit_label)

      hidden_field_tag(:submit_label, submit_label)
    end
  end
end
