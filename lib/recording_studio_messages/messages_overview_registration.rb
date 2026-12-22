# frozen_string_literal: true

module RecordingStudioMessages
  module MessagesOverviewRegistration
    def cache_key(context, config)
      Services::MessagesOverview::CacheKey.for(context, config)
    end

    def prepare(context, config)
      ::RecordingStudioDashboard::Preparation.content(
        Services::MessagesOverview.build(**options_from(context, config))
      )
    end

    def register_dashboard_widget!
      return unless defined?(::RecordingStudioDashboard)
      return if dashboard_widget_registered?

      ::RecordingStudioDashboard.register_widget(
        MessagesOverview::WIDGET_ID,
        component: self,
        default_span: 6,
        supported_spans: [6, 12],
        loading: :lazy,
        options: %i[title mine mounts limit]
      )
    end

    private

    def options_from(context, config)
      options = config.to_h.transform_keys(&:to_sym)
      {
        actor: actor_from(context),
        title: options[:title],
        mine: options.fetch(:mine, true),
        mounts: options.fetch(:mounts, []),
        limit: options.fetch(:limit, Services::MessagesOverview::PREVIEW_LIMIT),
        context: context
      }
    end

    def actor_from(context)
      return if context.nil?
      return context.actor if context.respond_to?(:actor)

      context
    end

    def dashboard_widget_registered?
      ::RecordingStudioDashboard.registry.widget(MessagesOverview::WIDGET_ID)
      true
    rescue KeyError
      false
    end
  end
end
