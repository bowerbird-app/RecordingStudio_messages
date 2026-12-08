# frozen_string_literal: true

require_relative "errors"
require_relative "scope"

module RecordingStudioMessages
  module Api
    class BoundAction
      attr_reader :placement, :action

      def initialize(handler_name, placement, action)
        @handler = Actions.const_get(handler_name)
        @placement = placement
        @action = action
      end

      def call(context)
        Errors.wrap { @handler.call(context, @placement) }
      end
    end

    module Actions
      class SendMessage
        def self.call(context, placement)
          new(context).deliver(placement)
        end

        def initialize(context)
          @context = context
        end

        def deliver(placement)
          group = Scope.conversation!(@context, placement, :edit)
          Target.serialize(RecordingStudioMessages.send_message(**line(group)))
        end

        def line(group)
          {
            group_recording: group,
            body: @context.params[:body],
            actor: @context.access_grant.actor,
            references: Array(@context.params[:references])
          }
        end
      end

      class ListConversations
        def self.call(context, placement)
          new(context).list(placement)
        end

        def initialize(context)
          @context = context
        end

        def list(placement)
          mount = Scope.mount!(@context, placement, :view)
          page = groups(mount)
          {
            records: page.map { |group| Target.serialize(group) },
            after_id: (page.last.id if page.length >= page_size)
          }
        end

        def groups(mount)
          requested = @context.params[:limit]
          RecordingStudioMessages.viewable_group_recordings(
            actor: @context.access_grant.actor,
            mount_recording: mount,
            unread: unread?,
            after: after_recording(mount),
            limit: requested.nil? || requested == "" ? page_size : requested.to_i.clamp(1, page_size)
          )
        end

        def page_size
          RecordingStudioMessages::MessageGroupsController::PAGE_SIZE
        end

        def unread?
          ActiveModel::Type::Boolean.new.cast(@context.params[:unread])
        end

        def after_recording(mount)
          raw = @context.params[:after_id].presence
          return if raw.blank?

          recording = @context.access_grant.accessible_recordings.find_by(id: raw)
          return recording if on_mount?(recording, mount)

          raise ::RecordingStudioApi::InvalidActionInputError, "after_id is not a conversation on this message center"
        end

        def on_mount?(recording, mount)
          recording&.recordable_type == MESSAGE_GROUP_TYPE && recording.parent_recording_id == mount.id
        end
      end

      class ReadThread
        def self.call(context, placement)
          new(context).read(placement)
        end

        def initialize(context)
          @context = context
        end

        def read(placement)
          group = Scope.conversation!(@context, placement, :view)
          rows = RecordingStudioMessages.message_recordings(group)
          { records: rows.map { |row| Target.serialize(row) } }
        end
      end

      class CreateGroup
        def self.call(context, placement)
          new(context).create(placement)
        end

        def initialize(context)
          @context = context
        end

        def create(placement)
          mount = Scope.mount!(@context, placement, :edit)
          require_title! if title_only_support?(placement)
          Target.serialize(RecordingStudioMessages.create_group(mount, **attrs(placement, mount)))
        end

        def require_title!
          return if given_title.present?

          raise ::RecordingStudioApi::InvalidActionInputError, "title is required"
        end

        def attrs(placement, mount)
          recipients = recipients_for(placement, mount)
          {
            actor: @context.access_grant.actor,
            title: conversation_title(mount, recipients),
            recipients: recipients,
            body: @context.params[:body]
          }
        end

        def given_title
          [@context.params[:subject], @context.params[:title]].find { |value| value.to_s.strip.present? }&.to_s&.strip
        end

        def conversation_title(mount, recipients)
          explicit = given_title
          return explicit if explicit.present?
          return Copy.t("inbox.new_untitled") if recipients.nil?
          return if recipients.blank?

          names = Contacts.resolve!(
            mount: mount,
            actor: @context.access_grant.actor,
            recipients: recipients
          ).map { |person| Contacts.display_name(person) }.compact_blank
          names.join(", ").truncate(MessageGroup::TITLE_MAX)
        end

        def recipients_for(placement, mount)
          return if omit_recipients?(placement, mount)

          raw = @context.params[:recipients]
          return raw unless raw.nil?

          []
        end

        def omit_recipients?(placement, mount)
          return true unless Contacts.enabled?(mount)

          title_only_support?(placement)
        end

        def title_only_support?(placement)
          support_request?(placement) && @context.params[:recipients].nil? && @context.params[:body].blank?
        end

        def support_request?(placement)
          placement.preset.equal?(Presets::SUPPORT)
        end
      end

      class RenameGroup
        def self.call(context, placement)
          new(context).rename(placement)
        end

        def initialize(context)
          @context = context
        end

        def rename(placement)
          group = Scope.conversation!(@context, placement, :edit)
          Target.serialize(RecordingStudioMessages.rename_group(**attrs(group)))
        end

        def attrs(group)
          {
            group_recording: group,
            title: @context.params[:title],
            actor: @context.access_grant.actor
          }
        end
      end

      class MarkRead
        def self.call(context, placement)
          new(context).mark(placement)
        end

        def initialize(context)
          @context = context
        end

        def mark(placement)
          group = Scope.conversation!(@context, placement, :view)
          RecordingStudioMessages.mark_read(group_recording: group, actor: @context.access_grant.actor)
          Target.serialize(group.reload)
        end
      end

      class Contact
        def self.call(context, placement)
          new(context, placement).deliver
        end

        def initialize(context, placement)
          @context = context
          @placement = placement
        end

        def deliver
          actor = signed_in_actor
          group = contact_group(message_center, actor)
          {
            conversation: Target.serialize(group),
            message: Target.serialize(RecordingStudioMessages.latest_message_recording(group))
          }
        end

        def signed_in_actor
          actor = @context.access_grant&.actor
          return actor if person?(actor)

          raise RecordingStudioMessages::Error, Copy.t("errors.sign_in_to_contact")
        end

        def person?(actor)
          actor.present? && !actor.is_a?(RecordingStudioApi::ApiClient)
        end

        def contact_group(mount, actor)
          group = begin_contact(mount, actor).group_recording
          return group if group.present?

          raise RecordingStudioMessages::Error, Copy.t("errors.sign_in_to_contact")
        end

        def begin_contact(mount, actor)
          RecordingStudioMessages.begin_public_contact(
            mount_recording: mount, name: nil, email: nil, body: @context.params[:body],
            current_actor: actor, request: nil, session: nil, tags: contact_tags(mount)
          )
        end

        def message_center
          mount = @placement.mount_binding.resolve(@context)
          return mount if mount&.recordable_type == MESSAGE_MOUNT_TYPE

          raise ::RecordingStudioApi::NotFoundError, "Message center not found"
        end

        def contact_tags(mount)
          PublicContact::TagToken.tags_for(mount: mount, token: @context.params[:tag_token])
        end
      end

      class UnreadCount
        def self.call(context, placement)
          new(context).count(placement)
        end

        def initialize(context)
          @context = context
        end

        def count(placement)
          mount = Scope.mount!(@context, placement, :view)
          groups = RecordingStudioMessages.viewable_group_recordings(
            actor: @context.access_grant.actor,
            mount_recording: mount,
            unread: true
          )
          { unread_count: groups.size }
        end
      end
    end
  end
end

require_relative "my_messages_actions"
