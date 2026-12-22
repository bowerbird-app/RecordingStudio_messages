# frozen_string_literal: true

module RecordingStudioMessages
  # The name a person sees for a conversation.
  # A stored title wins. Then the message center's group_title rule. Then a name built for this viewer.
  class GroupTitle
    Snapshot = Data.define(
      :granted_people, :first_sender, :parent, :parent_parent, :inherited, :receivers, :mount_owner
    )

    def self.for(group, viewer:, snapshot: nil)
      new(group, viewer, snapshot:).to_s
    end

    def initialize(group, viewer, snapshot: nil)
      @group = group
      @viewer = viewer
      @snapshot = snapshot
    end

    def to_s
      stored || center_title || computed
    end

    private

    def stored
      @group&.recordable&.title.to_s.strip.presence
    end

    def center_title
      rule = center_entry&.group_title
      return unless rule.respond_to?(:call)

      value = rule.call(@group, @viewer)
      return if value.nil?

      value.to_s.strip.presence
    end

    def center_entry
      mount = parent_recording
      return if mount.blank? || mount.recordable_type != MESSAGE_MOUNT_TYPE

      centers = RecordingStudioMessages.configuration.message_centers
      centers[center_key(mount)] || centers[[mount.recordable&.key.to_s, nil]]
    end

    def center_key(mount)
      parent_type = parent_parent_recording&.recordable_type.to_s.presence
      [mount.recordable&.key.to_s, parent_type]
    end

    def computed
      names = GroupTitlePeople.new(@group, @viewer, snapshot: @snapshot).names
      text = format_names(names)
      text.to_s.truncate(MessageGroup::TITLE_MAX)
    end

    def format_names(list)
      case list.length
      when 0
        Copy.t("inbox.new_untitled")
      when 1
        list.first
      when 2
        Copy.t("group.title_pair", a: list[0], b: list[1])
      else
        Copy.t("group.title_more", a: list[0], b: list[1], count: list.length - 2)
      end
    end

    def parent_recording
      return @snapshot.parent if @snapshot

      @group&.parent_recording
    end

    def parent_parent_recording
      return @snapshot.parent_parent if @snapshot

      parent_recording&.parent_recording
    end
  end

  # People in the computed name, in the order the copy expects.
  class GroupTitlePeople
    def initialize(group, viewer, snapshot: nil)
      @group = group
      @viewer = viewer
      @snapshot = snapshot
    end

    def names
      ordered.filter_map { |person| ActorName.for(person).presence }
    end

    private

    def ordered
      people = roster
      if (index = index_of(people, @viewer))
        people << people.delete_at(index)
      elsif (index = index_of(people, first_sender))
        people.unshift(people.delete_at(index))
      end
      people
    end

    def roster
      people = unique(granted_people)
      return people unless inherited?

      people = unique(people + [first_sender])
      return people if people.size >= 2

      unique(people + receivers)
    end

    def inherited?
      return @snapshot.inherited if @snapshot

      MountAccess.inherited?(@group&.parent_recording)
    end

    def receivers
      return Array(@snapshot.receivers) if @snapshot

      GroupTitleReceivers.new(@group, first_sender).people
    end

    # Grant time, then id. The owner is written first and recipients follow pick order.
    def granted_people
      return Array(@snapshot.granted_people) if @snapshot
      return [] unless defined?(RecordingStudioAccessible)
      return [] if @group.blank?

      scope = RecordingStudioAccessible.access_recordings_for(@group)
      scope.includes(:recordable).order(:created_at, :id).filter_map { |access| access.recordable&.actor }
    end

    def first_sender
      return @snapshot.first_sender if @snapshot
      return @first_sender if defined?(@first_sender)

      message = RecordingStudioMessages.message_recordings(@group).first
      @first_sender = sender_of(message)
    end

    def sender_of(message)
      event = created_event(message)
      return if event.blank?
      return event.association(:actor).target if event.association(:actor).loaded?

      event.actor
    end

    def created_event(message)
      return if message.blank?

      created = event_list(message).select { |event| event.action == "created" }
      created.min_by { |event| [event.occurred_at || event.created_at, event.created_at] }
    end

    def event_list(message)
      association = message.association(:events)
      return association.target if association.loaded?

      association.scope.to_a
    end

    def unique(people)
      seen = {}
      Array(people).compact.filter_map do |person|
        key = Contacts.identity(person)
        next if seen[key]

        seen[key] = true
        person
      end
    end

    def index_of(people, actor)
      return if actor.blank?

      identity = Contacts.identity(actor)
      people.index { |person| Contacts.identity(person) == identity }
    end
  end

  # The receiving side of an inherited conversation when the grants are only the contact.
  class GroupTitleReceivers
    def initialize(group, sender, parent: nil, mount_owner: :unset)
      @group = group
      @sender = sender
      @parent = parent
      @mount_owner = mount_owner
    end

    def people
      resolved = resolver_people
      return resolved if resolved.any?

      [owner].compact
    end

    private

    def resolver_people
      resolver = RecordingStudioMessages.configuration.public_contact_recipient_resolver
      return [] unless resolver.respond_to?(:call)

      mount = parent_recording
      return [] if mount.blank?

      Array(call_resolver(resolver, mount)).compact
    end

    def call_resolver(resolver, mount)
      kwargs = { mount_recording: mount, actor: @sender }
      kwargs[:tags] = {} if accepts_tags?(resolver)
      resolver.call(**kwargs)
    rescue ArgumentError
      resolver.call(mount_recording: mount, actor: @sender)
    end

    def accepts_tags?(resolver)
      parameters = resolver.respond_to?(:parameters) ? resolver.parameters : resolver.method(:call).parameters
      parameters.any? { |kind, name| kind == :keyrest || (%i[key keyreq].include?(kind) && name == :tags) }
    end

    def owner
      return @mount_owner unless @mount_owner == :unset

      created_actor(parent_recording) || created_actor(parent_recording&.parent_recording)
    end

    def parent_recording
      @parent || @group.parent_recording
    end

    def created_actor(recording)
      return if recording.blank?

      recording.events.where(action: "created").order(:occurred_at, :created_at).first&.actor
    end
  end
end
