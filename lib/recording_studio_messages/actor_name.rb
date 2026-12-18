# frozen_string_literal: true

module RecordingStudioMessages
  # Names for bubbles, computed conversation titles, and new-message notices.
  # `for` prefers RecordingStudioUser.display_name_for (name, then profile), then the email prefix.
  # `first_name` is the notice label: the profile first name, not that full display name.
  module ActorName
    module_function

    def for(actor)
      return if actor.blank?

      users_name(actor) || given_name(actor) || email_prefix(actor) || class_name(actor)
    end

    def first_name(actor)
      return if actor.blank?

      profile = profile_record(actor)
      profile_field(profile, :first_name, actor) ||
        actor_field(actor, :first_name) ||
        fallback_name(actor, profile)
    end

    def notice_line(body, actor)
      line = body.to_s
      name = first_name(actor)
      return line if name.blank? || line.blank?

      "#{name}: #{line}"
    end

    def given_name(actor)
      return unless actor.respond_to?(:name)

      actor.name.to_s.strip.presence
    end

    def class_name(actor)
      actor.class.name&.demodulize
    end

    def users_name(actor)
      return unless defined?(RecordingStudioUser)
      return unless RecordingStudioUser.respond_to?(:display_name_for)

      name = RecordingStudioUser.display_name_for(actor).to_s.strip
      return if name.blank?
      return if bare_email?(name, actor)
      return if unnamed?(name)

      name
    end

    def bare_email?(name, actor)
      return false unless actor.respond_to?(:email)

      email = actor.email.to_s
      email.present? && name.casecmp?(email)
    end

    def unnamed?(name)
      fallback = I18n.t("recording_studio_user.profile.unnamed_user", default: nil)
      fallback.present? && name == fallback.to_s
    end

    def email_prefix(actor)
      return unless actor.respond_to?(:email) && actor.email.present?

      actor.email.to_s.split("@").first.to_s.titleize.presence
    end

    def fallback_name(actor, profile)
      unstructured_name(actor) ||
        custom_display_name(actor) ||
        profile_field(profile, :last_name, actor) ||
        actor_field(actor, :last_name)
    end

    def unstructured_name(actor)
      %i[full_name name].filter_map { |field| named_word(actor, field) }.first
    end

    def named_word(actor, field)
      return unless actor.respond_to?(field)

      first_word(actor.public_send(field), actor)
    end

    def custom_display_name(actor)
      return unless actor.respond_to?(:display_name)
      return if profiled_display_name?(actor)

      first_word(actor.display_name, actor)
    end

    def profiled_display_name?(actor)
      actor.method(:display_name).owner.name == "RecordingStudioUser::ProfiledUser"
    end

    def profile_record(actor)
      return unless defined?(RecordingStudioUser)
      return unless RecordingStudioUser.respond_to?(:profile_for)

      RecordingStudioUser.profile_for(actor)
    end

    def profile_field(profile, field, actor)
      return if profile.blank?
      return unless profile.respond_to?(field)

      usable_name(profile.public_send(field), actor)
    end

    def actor_field(actor, field)
      return unless actor.respond_to?(field)

      usable_name(actor.public_send(field), actor)
    end

    def first_word(value, actor)
      usable_name(value.to_s.strip.split(/\s+/, 2).first, actor)
    end

    def usable_name(raw, actor)
      text = raw.to_s.strip
      return if text.blank?
      return if bare_email?(text, actor)
      return if unnamed?(text)

      text
    end
  end
end
