# frozen_string_literal: true

find_or_record_child = lambda do |recordable, root_recording, parent_recording|
  RecordingStudio::Recording.kept.find_by(
    root_recording: root_recording,
    parent_recording: parent_recording,
    recordable: recordable
  ) || RecordingStudio.record!(
    action: "created",
    recordable: recordable,
    root_recording: root_recording,
    parent_recording: parent_recording
  ).recording
end

find_or_grant = lambda do |recording, actor, role, manager|
  existing = RecordingStudioAccessible.access_recordings_for_actor(recording: recording, actor: actor)
  return existing.first if existing.present?

  if recording.parent_recording_id.blank? && RecordingStudioAccessible.access_recordings_for(recording).none?
    result = RecordingStudioAccessible.bootstrap_owner_access!(recording: recording, actor: actor)
    raise result.error if result.failure?
    return result.value if role.to_s == "admin"
  end

  result = RecordingStudioAccessible.grant_access(
    recording: recording,
    actor: actor,
    role: role,
    manager_actor: manager
  )
  raise result.error if result.failure?

  result.value
end

# Visible charcoal still so the inbox attachment is not a 1×1 speck.
tiny_png = lambda do
  ["89504e470d0a1a0a0000000d49484452000000f00000008808020000005646f169000001244944415478daeddd310d00400c03b132eaf06c3a943f8c47d125b26404d1eda9ee0731ca04081a040d82064123681034081a040d8246d020681034081a048da041d020681034081a4183a041d02068103482064183a041d02068040d82064183a041d0081a040d82064123681034081a040d8246d0206810349c053db31043d0081a040d82064123681034081a040d8246d020681034081a048da041d020681034081a4183a041d02068103482064183a041d02068040d82064183a041d0081a040d82064123682b1014b4ef515c2383a041d02068040d82064183a041d0081a040d82064183a01134081a040d82064123681034081a040d8246d020681034081a048da041d020681034081a4183a041d02068040d82064183a041d0081a040d82862b1fc45e9b46b93ff5200000000049454e44ae426082"].pack("H*")
end

staff = User.find_or_create_by!(email: "admin@admin.com") do |user|
  user.password = "Password"
  user.password_confirmation = "Password"
  user.confirmed_at = Time.current if user.class.column_names.include?("confirmed_at")
end
staff.update!(name: "Ada Staff") if staff.name != "Ada Staff"
staff.update_column(:confirmed_at, Time.current) if staff.class.column_names.include?("confirmed_at") && staff.confirmed_at.nil?

customer = User.find_or_create_by!(email: "casey@example.com") do |user|
  user.password = "Password"
  user.password_confirmation = "Password"
  user.confirmed_at = Time.current if user.class.column_names.include?("confirmed_at")
end
customer.update!(name: "Casey Patron") if customer.name != "Casey Patron"
customer.update_column(:confirmed_at, Time.current) if customer.class.column_names.include?("confirmed_at") && customer.confirmed_at.nil?

agent = Agent.find_or_create_by!(name: "Relay")

workspace = Workspace.find_or_create_by!(name: "Studio Workspace")
accessible_workspace = Workspace.find_or_create_by!(name: "Client Workspace")
private_workspace = Workspace.find_or_create_by!(name: "Private Workspace")
folder = Folder.find_or_create_by!(name: "Product Docs")
page = Page.find_or_create_by!(title: "Getting Started")
mailbox = Mailbox.find_or_create_by!(name: "Site mailbox")
admin_root = AdminRoot.find_or_create_by!(name: "Admin")

previous_actor = Current.actor
Current.actor = staff

begin
  root_recording = RecordingStudio.create_root_recording!(workspace, actor: staff)
  accessible_root_recording = RecordingStudio.create_root_recording!(accessible_workspace, actor: staff)
  private_root_recording = RecordingStudio.create_root_recording!(private_workspace, actor: staff)
  admin_root_recording = RecordingStudio.create_root_recording!(admin_root, actor: staff)

  folder_recording = find_or_record_child.call(folder, root_recording, root_recording)
  find_or_record_child.call(page, root_recording, folder_recording)
  brand_page = Page.find_or_create_by!(title: "Brand notes")
  find_or_record_child.call(brand_page, root_recording, root_recording)
  mailbox_recording = find_or_record_child.call(mailbox, root_recording, root_recording)

  find_or_grant.call(root_recording, staff, :admin, staff)
  find_or_grant.call(admin_root_recording, staff, :admin, staff)

  if RecordingStudioSiteSettings.recording_for(root_recording).blank?
    RecordingStudioSiteSettings.update!(root_recording, name: workspace.name, actor: staff)
  end

  support_mount = root_recording.ensure_message_mount(DummyCatalog::SUPPORT_KEY, actor: staff)
  inbox_mount = mailbox_recording.ensure_message_mount(DummyCatalog::INBOX_KEY, actor: staff)

  support_group = DummyCatalog.find_group_recording_under(support_mount, DummyCatalog::SUPPORT_TITLE) ||
    RecordingStudioMessages.create_group(
      support_mount,
      title: DummyCatalog::SUPPORT_TITLE,
      actor: staff
    )

  launch_group = DummyCatalog.find_group_recording_under(support_mount, DummyCatalog::LAUNCH_TITLE) ||
    RecordingStudioMessages.create_group(
      support_mount,
      title: DummyCatalog::LAUNCH_TITLE,
      actor: staff
    )

  inbox_group = DummyCatalog.find_group_recording_under(inbox_mount, DummyCatalog::INBOX_TITLE) ||
    RecordingStudioMessages.create_group(
      inbox_mount,
      title: DummyCatalog::INBOX_TITLE,
      actor: staff
    )

  empty_group = DummyCatalog.find_group_recording_under(support_mount, DummyCatalog::EMPTY_TITLE)
  if empty_group.blank?
    empty_group = RecordingStudio.record!(
      action: "created",
      recordable: RecordingStudioMessages::MessageGroup.new(title: DummyCatalog::EMPTY_TITLE),
      root_recording: support_mount.root_recording,
      parent_recording: support_mount,
      actor: staff
    ).recording
  end

  find_or_grant.call(support_group, staff, :admin, staff)
  find_or_grant.call(support_group, customer, :edit, staff)
  find_or_grant.call(support_group, agent, :view, staff)
  find_or_grant.call(launch_group, staff, :admin, staff)
  find_or_grant.call(launch_group, customer, :edit, staff)
  find_or_grant.call(inbox_group, customer, :edit, staff)

  support_bodies = [
    [staff, "The homepage hero feels a bit loud. Can we calm it down?"],
    [customer, "Yes — I can send a quieter crop this afternoon."],
    [agent, "I queued a smaller crop of the hero still."]
  ]
  support_bodies.each do |actor, body|
    existing = RecordingStudioMessages::Message.find_by(body: body)
    next if existing.present?

    Current.actor = actor
    RecordingStudio.record!(
      action: "created",
      recordable: RecordingStudioMessages::Message.new(body: body),
      root_recording: support_group.root_recording,
      parent_recording: support_group,
      actor: actor
    )
  end

  seed_seen_reader = lambda do |name, email|
    user = User.find_or_create_by!(email: email) do |record|
      record.password = "Password"
      record.password_confirmation = "Password"
      record.confirmed_at = Time.current if record.class.column_names.include?("confirmed_at")
    end
    user.update!(name: name) if user.name != name
    find_or_grant.call(support_group, user, :view, staff)
    user
  end
  jules = seed_seen_reader.call("Jules Early", "jules@example.com")
  riley = seed_seen_reader.call("Riley One", "riley@example.com")
  sam = seed_seen_reader.call("Sam Overflow", "sam@example.com")
  kit = seed_seen_reader.call("Kit Extra", "kit@example.com")
  support_messages = support_bodies.filter_map do |_actor, body|
    recordable = RecordingStudioMessages::Message.find_by(body: body)
    next if recordable.blank?

    RecordingStudio::Recording.kept.find_by(recordable: recordable, parent_recording: support_group)
  end
  if support_messages.size >= 3
    origin = Time.zone.now.change(hour: 10, min: 0, sec: 0)
    origin -= 1.day if (origin + 25.minutes) > Time.current
    [ 0, 5, 25 ].each_with_index do |minutes, index|
      recording = support_messages[index]
      stamped = origin + minutes.minutes
      recording.update_columns(created_at: stamped, updated_at: stamped)
    end
    support_messages = support_messages.map(&:reload)
    RecordingStudioMessages::MessageGroup.unscoped.where(id: support_group.recordable_id).update_all(
      last_message_at: support_messages.last.created_at
    )

    pin_seen = lambda do |actor, message|
      RecordingStudioMessages::Services::MessageReads.new(actor: actor).upsert_cursor(
        group_recording: support_group,
        last_read_at: message.created_at,
        last_read_message_recording_id: message.id
      )
    end
    pin_seen.call(jules, support_messages[0])
    pin_seen.call(customer, support_messages[1])
    [ agent, riley, sam, kit ].each { |actor| pin_seen.call(actor, support_messages[2]) }
  end

  launch_bodies = [
    [staff, "Can we lock the launch copy tonight?"],
    [customer, "I will send a quieter line this evening."]
  ]
  launch_bodies.each do |actor, body|
    existing = RecordingStudioMessages::Message.find_by(body: body)
    next if existing.present?

    Current.actor = actor
    RecordingStudio.record!(
      action: "created",
      recordable: RecordingStudioMessages::Message.new(body: body),
      root_recording: launch_group.root_recording,
      parent_recording: launch_group,
      actor: actor
    )
  end

  inbox_bodies = [
    [customer, "Did the press stills land?"],
    [staff, "They are in. I attached the first frame."]
  ]
  inbox_bodies.each do |actor, body|
    existing = RecordingStudioMessages::Message.find_by(body: body)
    next if existing.present?

    Current.actor = actor
    RecordingStudio.record!(
      action: "created",
      recordable: RecordingStudioMessages::Message.new(body: body),
      root_recording: inbox_group.root_recording,
      parent_recording: inbox_group,
      actor: actor
    )
  end

  attached_message = RecordingStudio::Recording.find_by(
    recordable: RecordingStudioMessages::Message.find_by(body: "They are in. I attached the first frame.")
  )
  if attached_message
    Current.actor = staff
    existing = attached_message.attachments.to_a
    tiny = existing.select { |recording| recording.recordable&.file&.byte_size.to_i < 200 }
    tiny.each do |recording|
      recording.remove_attachment(actor: staff)
    end
    if attached_message.attachments.none?
      attached_message.import_attachment(
        io: StringIO.new(tiny_png.call),
        filename: "hero-still.png",
        content_type: "image/png",
        actor: staff,
        name: "Hero still"
      )
    end
  end
ensure
  Current.actor = previous_actor
end

RecordingStudioMessages::Services::MyGroupRecordings.backfill_last_message_at!

puts "Seeded: admin@admin.com / Password (Ada Staff)"
puts "Seeded: casey@example.com / Password (Casey Patron)"
puts "Seeded: Workspace '#{workspace.name}' with root recording ##{root_recording.id}"
puts "Seeded: Workspace '#{accessible_workspace.name}' with root recording ##{accessible_root_recording.id}"
puts "Seeded: Workspace '#{private_workspace.name}' with root recording ##{private_root_recording.id}"
puts "Seeded: Folder '#{folder.name}' and page '#{page.title}'"
puts "Seeded: Mailbox '#{mailbox.name}'"
puts "Seeded: support mount (Studio help, Launch notes) and inbox mount with conversations"
puts "Seeded: empty conversation '#{empty_group.recordable.title}'"
puts "Seeded: Admin root '#{admin_root.name}'"
