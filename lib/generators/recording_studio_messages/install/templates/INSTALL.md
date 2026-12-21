RecordingStudioMessages install complete.

Next steps:

1. Include `RecordingStudio::Capabilities::Messages.to` on each host type that should hold a mount.
2. Register `MessageMount`, `MessageGroup`, `Message`, and `RecordingStudioAttachable::Attachment` in `config/initializers/recording_studio.rb`.
3. Review `config/initializers/recording_studio_messages.rb`.
4. Install migrations with `bin/rails generate recording_studio_messages:migrations` (plus Accessible, Attachable, and Notifications).
5. Apply the migrations with `bin/rails db:migrate`.
6. Run `bin/rails tailwindcss:build` if you use Tailwind CSS.
7. Pin `flat_pack/copy` in the host importmap (`to: "flat_pack/copy.js"`) so InlineEdit can load. Flatpack 0.2 renders icons on the server, so do not pin `flat_pack/heroicons` and do not register a `flat-pack--icon` controller. `pin_all_from` on Flatpack controllers already loads `flat-pack--chat-timestamp-reveal`. If the host copied `build_stimulus.js`, register `ChatTimestampRevealController` as `flat-pack--chat-timestamp-reveal`. Pin `recording_studio_messages/controllers` the same way so the composer can keep pending references.
8. Mount Accessible and Attachable next to this engine. Adjust auth, layout, and current actor integration to match your host app. Auth stays on Accessible.
9. Keep strict declarations enabled and add `recording_studio_recordable(...)` to every configured recordable before running `RecordingStudio.validate_recordable_declarations!`.
10. Call `message_center_picker` for the message center list, or `message_center_picker_modal` when the page already has its own Messages way-in and only needs the modal. Link to `my_messages_path` for the cross-mount inbox of conversations the current actor was added to. Mount message centers honor `unread=1` the same way. Override `messages_list_toolbar(mount:, actor:)` when the host needs a control beside the unread toggle. `messages_list_header_title(mount:, actor:)` shows the message center name. Override it to use a different name, or return nil to leave the title blank. Pass `contacts:` on `Messages.to` when the message center should offer New message. Omit it to keep that flow off.
