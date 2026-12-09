# frozen_string_literal: true

module RecordingStudioMessages
  # One display name for bubbles and computed conversation titles.
  # Prefers RecordingStudioUser.display_name_for (name, then profile), then the email prefix.
  module ActorName
    module_function

    def for(actor)
      return if actor.blank?

      users_name(actor) || given_name(actor) || email_prefix(actor) || class_name(actor)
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
  end
end
