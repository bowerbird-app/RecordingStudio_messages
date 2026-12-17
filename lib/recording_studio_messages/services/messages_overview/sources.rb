# frozen_string_literal: true

module RecordingStudioMessages
  module Services
    class MessagesOverview
      class Sources
        def self.parse(mounts, context)
          new(mounts, context).list
        end

        def self.call_with(value, context)
          new(value, context).call_with
        end

        def initialize(mounts, context)
          @mounts = mounts
          @context = context
        end

        def list
          Array(call_with).filter_map { |entry| coerce(entry) }.uniq { |mount| mount.recording.id }
        end

        def call_with
          resolve(@mounts)
        end

        private

        def resolve(value)
          return value unless value.respond_to?(:call)
          return value.call if value.arity.zero?

          value.call(@context)
        end

        def coerce(entry)
          return MessagesOverview::Mount.new(entry, nil) if entry.is_a?(RecordingStudio::Recording)
          return from_hash(entry) if entry.is_a?(Hash)

          raise ArgumentError, "pass mount recordings or mount specs"
        end

        def from_hash(entry)
          data = entry.to_h.transform_keys(&:to_sym)
          recording = data[:mount] || data[:recording]
          raise ArgumentError, "pass a mount recording" unless recording.is_a?(RecordingStudio::Recording)

          MessagesOverview::Mount.new(recording, label_text(data[:label], recording))
        end

        def label_text(value, recording)
          value = value.call(recording) if value.respond_to?(:call)
          value.to_s.strip.presence
        end
      end
    end
  end
end
