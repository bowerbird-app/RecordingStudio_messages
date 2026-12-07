# frozen_string_literal: true

ENV["RAILS_ENV"] ||= "test"

require_relative "../config/environment"
require "rails/test_help"
require "recording_studio_notifications/test_helpers"

module RenderedHeroiconAssertions
  def assert_rendered_heroicon(name, variant: "outline", selector: "svg")
    inner = FlatPack::Heroicons.fetch(variant, name)
    flunk "missing #{variant} heroicon #{name}" if inner.blank?

    matches = css_select(selector).select { |node| heroicon_markup_includes?(node.inner_html, inner) }
    assert_predicate matches, :any?, "expected rendered #{variant} #{name} inside #{selector}"
  end

  private

  def heroicon_markup_includes?(html, inner)
    normalize_heroicon_markup(html).include?(normalize_heroicon_markup(inner))
  end

  def normalize_heroicon_markup(markup)
    markup.to_s.gsub(%r{<([a-zA-Z0-9:-]+)([^>]*?)/>}, '<\1\2></\1>')
  end
end

ActiveSupport::TestCase.include RenderedHeroiconAssertions
ActiveSupport::TestCase.include RecordingStudioNotifications::TestHelpers

# Keep notice assertions working without running every Active Job (variant
# preprocessing in seeds needs to stay queued on the test adapter).
module PerformMessagesNotifyJobs
  def after_setup
    super
    adapter = ActiveJob::Base.queue_adapter
    return unless adapter.respond_to?(:perform_enqueued_jobs=)
    return if @leave_notify_jobs_queued

    adapter.filter = lambda { |job|
      job.is_a?(RecordingStudioMessages::NotifyGrantedActorsJob)
    }
    adapter.perform_enqueued_jobs = true
    adapter.perform_later_jobs = true if adapter.respond_to?(:perform_later_jobs=)
  end
end
ActiveSupport::TestCase.prepend(PerformMessagesNotifyJobs)

# Users 0.46 grants access only to a confirmed user. Actors created in these
# tests omit that timestamp, so they are confirmed here. Pass confirmed_at: nil
# to keep an unconfirmed account.
module ConfirmAccessActors
  def create!(attributes = nil, &block)
    super(confirm_access_actor(attributes), &block)
  end

  def confirm_access_actor(attributes)
    return attributes unless attributes.is_a?(Hash)
    return attributes if attributes.key?(:confirmed_at) || attributes.key?("confirmed_at")

    attributes.merge(confirmed_at: Time.current)
  end
end
User.singleton_class.prepend(ConfirmAccessActors)
