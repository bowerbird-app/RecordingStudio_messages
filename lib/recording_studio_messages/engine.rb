# frozen_string_literal: true

require_relative "engine_frontend"
require_relative "api"

module RecordingStudioMessages
  class Engine < ::Rails::Engine
    isolate_namespace RecordingStudioMessages
    include EngineFrontend

    class << self
      def apply_model_extensions(target)
        apply_extensions(target, extensions_for(:model, extension_keys_for(target)))
      end

      def apply_controller_extensions(target)
        apply_extensions(target, extensions_for(:controller, extension_keys_for(target)))
      end

      private

      def extensions_for(kind, names)
        hooks = RecordingStudioMessages.configuration.hooks
        Array(names).flat_map do |name|
          if kind == :model
            hooks.model_extensions_for(name)
          else
            hooks.controller_extensions_for(name)
          end
        end
      end

      def apply_extensions(target, extensions)
        return unless target

        applied = target.instance_variable_get(:@recording_studio_messages_applied_extensions) || identity_hash

        extensions.flatten.compact.each do |extension|
          next if applied[extension]

          target.class_eval(&extension)
          applied[extension] = true
        end

        target.instance_variable_set(:@recording_studio_messages_applied_extensions, applied)
      end

      def extension_keys_for(target)
        names = [target.name, target.name&.demodulize].compact.uniq
        names.map(&:to_sym)
      end

      def identity_hash
        {}.compare_by_identity
      end
    end

    initializer "recording_studio_messages.message_center_helper" do
      ActiveSupport.on_load(:action_controller_base) do
        helper RecordingStudioMessages::MessageCenterHelper
        helper RecordingStudioMessages::MessageCenterPageNavHelper
      end
    end

    initializer "recording_studio_messages.before_initialize", before: "recording_studio_messages.load_config" do |_app|
      RecordingStudioMessages.configuration.hooks.run(:before_initialize, self)
    end

    initializer "recording_studio_messages.load_config" do |app|
      # Load config/recording_studio_messages.yml via Rails config_for if present
      if app.respond_to?(:config_for)
        begin
          yaml = begin
            app.config_for(:recording_studio_messages)
          rescue StandardError
            nil
          end
          RecordingStudioMessages.configuration.merge!(yaml) if yaml.respond_to?(:each)
        rescue StandardError => _e
          # ignore load errors; host app can provide initializer overrides
        end
      end

      # Merge Rails.application.config.x.recording_studio_messages if present
      if app.config.respond_to?(:x) && app.config.x.respond_to?(:recording_studio_messages)
        xcfg = app.config.x.recording_studio_messages
        if xcfg.respond_to?(:to_h)
          RecordingStudioMessages.configuration.merge!(xcfg.to_h)
        else
          begin
            # try converting OrderedOptions
            hash = {}
            xcfg.each_pair { |k, v| hash[k] = v } if xcfg.respond_to?(:each_pair)
            RecordingStudioMessages.configuration.merge!(hash) if hash&.any?
          rescue StandardError => _e
            # ignore
          end
        end
      end

      # Run on_configuration hooks after config is loaded
      RecordingStudioMessages.configuration.hooks.run(:on_configuration, RecordingStudioMessages.configuration)
    end

    # Run after_initialize hooks
    initializer "recording_studio_messages.after_initialize", after: "recording_studio_messages.load_config" do |_app|
      RecordingStudioMessages.register_integration!
      RecordingStudioMessages.configuration.hooks.run(:after_initialize, self)
    end

    initializer "recording_studio_messages.register_recording_studio_integration" do |app|
      RecordingStudioMessages.register_integration!

      app.config.after_initialize do
        RecordingStudioMessages.register_integration!
      end

      config.to_prepare do
        RecordingStudioMessages::MembershipLock.install_authorizer_wrap!
        RecordingStudioMessages::InboxCard.register_dashboard_widget!
        RecordingStudioMessages::MessagesOverview.register_dashboard_widget!
        RecordingStudioMessages.register_message_received_reply_handler!
      end
    end

    initializer "recording_studio_messages.apply_model_extensions" do
      config.to_prepare do
        next unless defined?(ActiveRecord::Base)

        ActiveRecord::Base.descendants.each do |model|
          next if model.abstract_class?

          RecordingStudioMessages::Engine.apply_model_extensions(model)
        end
      end
    end

    initializer("recording_studio_messages.admin") { config.to_prepare { Admin.register! } }

    initializer "recording_studio_messages.apply_controller_extensions" do
      config.to_prepare do
        next unless defined?(ActionController::Base)

        ActionController::Base.descendants.each do |controller|
          RecordingStudioMessages::Engine.apply_controller_extensions(controller)
        end
      end
    end
  end
end

require_relative "engine_mcp"
