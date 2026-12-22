# Recording Studio Messages

One gem for every conversation message center. A host enables `:messages` on a recording, then hangs one keyed mount per message center — staff help, a site inbox, or both at once.

People and agents stay actors. Membership is an Accessible grant on the conversation, not a child record.

## How it fits together

```text
Any recording that enables :messages
└── MessageMount (key: support, inbox, …)
    └── Conversation
        ├── Access grants (people and agents)
        └── Messages
            └── Attachments
```

Two message centers are two mounts of this gem, not two gems.

## Message center picker

The picker lists message centers that already exist and that the current person can open. It does not invent a row for a mount that was never created. The default check matches the inbox. The person can view the parent.

`message_center_picker` renders a Messages button and a small modal together. The button is a link to `/message_centers`. With JavaScript, the click opens the modal instead of leaving the page. The modal keeps the Messages title and close control, then loads the same list in a Turbo Frame. While that frame is in flight, the modal shows two shimmer rows in the same card. The full page still draws the list on the first response.

`message_center_picker_modal` draws that same modal without the button. Pass `title:` to replace the heading, or leave it blank for `RecordingStudioMessages.message_center_title`. Pass `root:` when the loaded list should follow the current root. The modal still appears at most once on a page, including when `message_center_picker` or `messages_register_center_page_nav` also run.

My Messages is the first row when someone is signed in. It links to `my_messages_path`. Its unread count skips conversations already counted on the centers in the list. An empty list uses Flatpack Empty State: "No messages", or "No unread messages right now" when the unread-only filter is on. One sentence under the title explains that conversations appear when you contact a site, when someone contacts you, or when someone starts a conversation with you.

Register a mount key when you want a name, icon, hint, link, order, access check, or a group title rule. `parent_type:` is optional. A more specific parent type wins over a key-only entry. A hint or link can be a string or a proc. The hint proc receives the parent recording. The link proc receives the mount recording. An access proc receives the actor and the mount recording. `group_title:` is a proc that receives the group recording and the viewer. See Group names.

An unregistered mount still appears. The label is the parent name or title, or "Messages". The icon is `inbox`. The link is the gem inbox for that mount.

```ruby
RecordingStudioMessages.register_message_center(
  :support,
  parent_type: "Workspace",
  label: "Studio help",
  hint: ->(parent) { parent.recordable.name },
  icon: "lifebuoy",
  href: ->(mount) { staff_message_center_path(mount_id: mount.id) },
  position: 20
)

<%= message_center_picker %>
<%= message_center_picker(root: current_root_recording, label: "Inbox") %>
<%= message_center_picker_modal %>
<%= message_center_picker_modal(title: "Inbox", root: current_root_recording) %>
```

`RecordingStudioMessages.message_centers(actor:, root: nil, inbox_path:, mine_path:)` returns the rows. The picker passes the gem inbox and My Messages paths. Pass those when you call the query yourself, so an unregistered mount and My Messages have links. `RecordingStudioMessages.unread_count(actor:, mount_recording:)` counts unread conversations on one mount. `unread_count(actor:)` is still the My Messages total, before the picker removes double counts.

Set `message_center_title`, `message_center_trigger`, `message_center_mine_label`, `message_center_mine_hint`, or `message_center_empty` on the configuration when the default copy should change. Those `config.message_center_*` strings are locale-insensitive. The same text is used in every language. Leave them unset and translate `recording_studio.messages.message_centers.*` in YAML. A signed-out visit to `/message_centers` redirects away. An empty list renders the empty line and does not raise. On that page the back control uses history, with the host root as the fallback, and the tooltip is Back. The close X appears only when the page is opened with `return_to`. On a wide window the same page is Flatpack `Grid` `cols: 2`: the centers `List` in a bordered, padded Flatpack `Card` in the first item, with a divider between rows, and an empty second item. The picker modal uses that same list. A plain GET has no selected center. `?center=` does not fill column 2. Refresh and in-app back keep that query. The unread bell on that pane toggles `?unread=1` on the current URL, keeps `center` and `thread`, and stays inside the split frame. Below `md` the layout stacks list then pane. My Messages and a mount inbox back to a same-origin `return_to` or referer, and to this picker only when neither is present. An empty selected center, or unread-only with no matches, is Flatpack Empty State in the threads list and the pane, with no thread title or composer. A mount that sets `empty_thread:` uses that copy; My Messages stays on `inbox.empty`. Those screens, and a thread show, register the other centers as one page-nav dropdown. A Messages way-in in that menu opens the picker modal. A host picker item already registered there is left in place.

## Group names

A conversation stores a title only when someone types one. That is the title passed to `create_group` or `rename_group`. A stored title always wins. Clearing the header name stores nil, and the computed name comes back.

When nothing is stored, the name is chosen for the person looking.

Pass `group_title:` where you register that message center. The callable receives the group recording and the viewer. A string is the name. Nil falls through to the gem default. An unregistered center has no rule. There is no app-wide hook.

```ruby
RecordingStudioMessages.register_message_center(
  :inbox,
  parent_type: "Mailbox",
  group_title: ->(group, viewer) { nil }
)
```

The gem default uses participant display names. Two people use `group.title_pair` (`"%{a} x %{b}"`): the other person, then the viewer. Three or more use `group.title_more` (`"%{a}, %{b} +%{count}"`): the first two other people, then how many names are left. With exactly three people that reads "A, B +1". When the viewer is not a participant, the first message's sender is listed first.

`RecordingStudioMessages::ActorName` supplies each name. It prefers `RecordingStudioUser.display_name_for` (the user's name, then the profile first and last name). When that result is the raw email or the unnamed-user fallback, the titleized email prefix is used instead. Message bubbles use the same resolver.

`ActorName.first_name` is the label on a new-message notice. It uses the profile first name, or the actor's own first name, including a two-word first name, and does not append the last name. When the first name is blank, it uses the first word of `full_name`, `name`, or a custom display name, then a last name. It does not use the email prefix. Bubbles and conversation titles still use `ActorName.for`.

On an inherited mount the grants may only be the contact. The name also includes the first message's sender. When that is still one person, it adds the people from `public_contact_recipient_resolver`, or the mount owner when that resolver returns nobody.

`RecordingStudioMessages::GroupTitle.for(group, viewer:)` is the lookup. Inbox rows, the panel header, the page heading, each notification `conversation` param, and the API conversation `title` all use it.

The mount list sorts by latest message time, then recording id. The visible name depends on the viewer, so it is not a sort key.

The helper is available in host views. One picker per page keeps the modal id unique.

| Type | Role | Access |
|---|---|---|
| `MessageMount` | Keyed child of a messages-enabled recording | Capability-owned |
| `MessageGroup` | A conversation | Accessible |
| `Message` | A line in that conversation | Attachable |

Notifications stay on their own tables. After a send commits, `NotifyGrantedActorsJob` calls `RecordingStudioNotifications.notify_each`. Do not add a Notifications → Messages dependency. Message group tags are a join table next to this tree, not children. Hosts choose the keys. Message references are the same kind of fact table. They point a line at another recording. They are not children.

## Install

Add the gem next to Recording Studio 7, Accessible, Attachable, Notifications, and Flatpack.

```ruby
# Gemfile
gem "recording_studio", "~> 7.8", github: "bowerbird-app/RecordingStudio", tag: "v7.8.0"
gem "recording_studio_accessible", "~> 0.69", github: "bowerbird-app/RecordingStudio_accessible", tag: "v0.69.1"
gem "recording_studio_attachable", "~> 0.34", github: "bowerbird-app/RecordingStudio_attachable", tag: "v0.34.0"
gem "recording_studio_notifications", "~> 0.25", github: "bowerbird-app/RecordingStudio_notifications", tag: "v0.25.0"
gem "flat_pack", "~> 0.2", github: "bowerbird-app/flatpack", tag: "v0.2.32"
gem "view_component", "4.19.0"
gem "recording_studio_messages", github: "bowerbird-app/RecordingStudio_messages"
```

```ruby
# gemspec / host Gemfile constraints
gem "recording_studio", ">= 7.0", "< 8.0"
gem "recording_studio_accessible", ">= 0.69.1", "< 1.0"
gem "recording_studio_attachable", ">= 0.28.0", "< 1.0"
gem "recording_studio_notifications", ">= 0.25.0", "< 1"
gem "flat_pack", ">= 0.1.349"
```

Then:

```bash
bundle install
bin/rails generate recording_studio_messages:install
bin/rails generate recording_studio_messages:migrations
bin/rails generate recording_studio_accessible:migrations
bin/rails generate recording_studio_attachable:migrations
bin/rails generate recording_studio_notifications:migrations
bin/rails db:migrate
```

## Admin

Site admins can open a read-only Message centers section when the host installs Recording Studio Admin (2.20 or newer, including 2.24) and turns the section on. Messages does not depend on Admin. `RecordingStudioMessages::Admin.register!` runs from `config.to_prepare` and does nothing when Admin is not loaded.

```ruby
class AdminRoot < ApplicationRecord
  recording_studio_admin_sections do
    section :message_centers
  end
end
```

The section charts messages sent, conversations started, and contact requests. Three screens list message centers, conversations, and contact requests. They do not show message text or files, and they have no send, rename, delete, or access controls. Open on a conversation is a link to the mounted messages engine. It is omitted when that engine is not mounted.

### Composer actions and message cards

Other gems can add a + menu item and a card under a line. This gem does not name those gems. Register in a host or gem initializer.

`register_composer_action` adds an item next to **Upload files or images**. The `if:` proc receives the conversation, the current actor, and the message center mount. A missing `if:` keeps the item. The + menu renders every item that returns true.

Messages owns the modal. It renders one Flatpack modal per item (id, title from `title:` or `label`, close control, `size:` default `:sm`). Pass exactly one of `partial:` or `src:`. `partial:` is a light body. `src:` is a URL (or a proc of `(group, actor, mount)` that returns one). Search and pickers should use `src:` with their own endpoint and their own Accessible checks. The shell loads that URL in a Turbo frame with `loading: lazy` when the modal opens. The body receives `group_recording`, `actor`, `mount`, and `action`. Do not render `FlatPack::Modal` or match a `modal_id` in the gem.

The body inserts into the composer with a document event. The composer closes the open action modal when that event fires:

```js
window.dispatchEvent(new CustomEvent("messages:composer-insert", {
  bubbles: true,
  detail: {
    reference: { recording_id: "…", title: "Brand notes", url: "/pages/…" }
  }
}))
```

A `reference` becomes a removable chip in the composer attachments slot and submits as `message[references]`. It does not insert title or URL text. Optional `text` still appends to the box for hosts that need a paste. Do not parse references out of the body.

`send_message(..., references:)` writes those rows in the same commit as the line. Each value may be a recording, an id, or `{ recording_id:, title:, url: }`. The sender must have Accessible `:view` on the target. The target must sit in the subtree of the mount's parent (the messages-enabled recording). The stored body stays as sent. A blank body is allowed when a reference or file is present. `preview_text(body, references:)` supplies notice and inbox fallback copy from the titles when the body is blank.

`register_message_embed` remains an override for a recordable class name. Unregistered types use Flatpack `Chat::LinkCard` in their own MessageGroup `messages` slot below the bubble. Render loads one page of references in one query, then filters with Accessible `recordings_for` on each distinct parent. Missing, trashed, and unseen targets still render a slot with no `href`, so the kit paints Unavailable. They do not leak a title.

```ruby
RecordingStudioMessages.register_composer_action(
  :attach_page,
  label: "Attach a page",
  icon: "document-text",
  src: ->(_group, _actor, mount) { dummy_page_picker_path(mount_id: mount.id) },
  if: ->(_group, actor, mount) { actor.present? && mount.present? }
)

RecordingStudioMessages.register_message_embed("Page", partial: "dummy/page_embed")

RecordingStudioMessages.send_message(
  group_recording: group,
  body: "See this page.",
  actor: current_actor,
  references: [{ recording_id: page.id, title: "Brand notes", url: "/pages/#{page.id}" }]
)
```

Pin `recording_studio_messages/controllers` in the host importmap so `recording-studio-messages--composer` loads. The dummy pin sits next to the Admin pin. **Upload files or images** is a label for `message[files][]`. That controller previews the pick: an image thumbnail, or a removable chip with the file name. The form still posts multipart. Message bodies auto-link `http` and `https` only. The helper escapes first, then wraps. `javascript:` and `data:` stay text.

The dummy staff message center proves the + item, a lazy picker with **Find a page**, a pending composer chip, Brand notes LinkCards (outgoing and incoming), and the Unavailable card. Screenshots live in `docs/screenshots/composer-pending-reference-desktop.png`, `docs/screenshots/message-link-card-outgoing-desktop.png`, `docs/screenshots/message-link-card-incoming-desktop.png`, `docs/screenshots/message-link-card-unavailable-desktop.png`, and the matching `*-mobile.png` files.

### Upgrading to 0.57.3

Messages `0.57.3` lists `:push` on the message notice types so people can turn on Push in Notification preferences.

1. Install Messages `0.57.3`. There is no Messages migration.
2. `:message_received`, `:message_received_personal`, and `:message_received_staff` include `:push` in `available_channels`. Defaults stay the same, so Push is off until someone opts in.
3. There is no new ENV. No host call change.

### Upgrading to 0.57.1

Messages `0.57.1` keeps a workspace member's new-message notice on the conversation root when `admin_notification_root` is set.

1. Install Messages `0.57.1`. There is no Messages migration.
2. `:message_received_staff` is filed on the admin root only for recipients who cannot `:view` the conversation root. Workspace members and workspace admins keep the workspace bell.
3. There is no new ENV. No host call change.

### Upgrading to 0.57.0

Messages `0.57.0` types the show output of `Message`, `MessageGroup`, and `MessageMount` for Recording Studio API `1.31.0`.

1. Install Messages `0.57.0`. There is no Messages migration.
2. Hosts need `recording_studio_api` >= `1.31.0`. The gemspec requires `>= 1.31.0`, `< 2.0`.
3. Show still returns `body`, `title`, and `key`. `body` and `title` are nullable strings. `key` is a string. No host call change. No new ENV.

### Upgrading to 0.56.15

Messages `0.56.15` drops the leftover Turbo Frame around the full-page message centers Grid. A row click is a normal visit into that center.

1. Install Messages `0.56.15`. There is no Messages migration.
2. `GET /message_centers` is still `Grid` `cols: 2`. There is no `turbo-frame#messages-message-centers` on that page.
3. A row click is `row.href` with no `data-turbo-frame` or `data-turbo-action`. My Messages is `my_messages_path`. Each center is that center's messages page. Same as `0.56.9`.
4. The Messages picker modal is unchanged. No host call change. No new ENV.

### Upgrading to 0.56.14

Messages `0.56.14` puts the full-page message centers index on a plain two-column Flatpack Grid. Column 2 stays blank. A row click is still a plain link into that center.

1. Install Messages `0.56.14`. There is no Messages migration.
2. `GET /message_centers` is `Grid` `cols: 2`. The list is column 1. Column 2 stays empty, including with `?center=`.
3. A row click is `row.href` with no Turbo Frame (My Messages or the mount inbox), as in `0.56.9`.
4. The Messages picker modal is unchanged. No host call change. No new ENV.

### Upgrading to 0.56.13

Messages `0.56.13` keeps the full-page message centers index as two columns, leaves column 2 blank, and opens a center with a plain row link.

1. Install Messages `0.56.13`. There is no Messages migration.
2. `GET /message_centers` is the `340px` split list. Column 2 stays empty, including with `?center=`.
3. A row click is `row.href` with no Turbo Frame (My Messages or the mount inbox), as in `0.56.9`.
4. Drop `recording_studio.messages.message_centers.pick_title` if you translated it. Page-nav dropdown links still use `?center=`. The Messages picker modal is unchanged. No host call change. No new ENV.

### Upgrading to 0.56.12

Messages `0.56.12` puts other centers in one Flatpack page-nav dropdown (index and thread show), leaves a plain GET of `/message_centers` as the two-column list plus a pick empty state, and keeps one Accessible face group in the thread header.

1. Install Messages `0.56.12`. There is no Messages migration.
2. A plain GET of `/message_centers` no longer opens My Messages. Pass `?center=` or tap a row.
3. Translate `recording_studio.messages.message_centers.pick_title` if you ship extra locales.
4. Hosts that registered a Messages picker item still keep it. No host call change. No new ENV.

### Upgrading to 0.56.11

Messages `0.56.11` makes the full-screen picker a two-column `Chat::Layout` with a `340px` centers sidebar and `Chat::Layout` only around threads and the pane, follows `return_to` then referer for back through Flatpack `ReturnTo.safe_url`, shows one Empty State in the chat card when a center is empty or unread-only matches nothing (no thread-list column; the unread toggle stays when the filter caused the empty list), filters unread with `unread=1`, and registers other centers in the default-layout page-nav dropdown on `/message_centers?center=`. Thread faces use one Accessible avatar group with `scope: :all`, so inherited grants still show. Managers with `hide_access` off get `recording_studio_accessible_avatars` (faces plus manage). Everyone else, and `hide_access` mounts, get `recording_studio_accessible_viewer_avatars`. `hide_access` hides **+ Access**, not the faces. Full-page thread show passes `show_people: true`. `message_center_picker` still opens the Flatpack modal. A host Messages page-nav picker item stays the way in. A plain GET of `/message_centers` stays the two-column page.

1. Install Messages `0.56.11`. There is no Messages migration. Pin Accessible `0.69.1`.
2. Hosts that linked at the picker as a full-page list still get that list; wide windows show the selected center beside a `340px` centers column.
3. `?center=` is the mount recording id (or `my_messages`). A value that is not one of the signed-in person's rows opens My Messages. Two mounts that share a registry key stay distinct. Page-nav labels use the parent recording title. Page-nav links use that same picker URL, not `message_groups_path`.
4. The picker pane renders the selected center with `plain: true`, so host `messages_panel_right_header` / `_mobile` / `messages_panel_after` hooks do not run in `MessageCentersController`. Open the center's `message_groups` URL for those hooks.
5. A host Messages `register_page_nav` item with picker data, or `message_center_picker`, opens the modal. A plain GET of `/message_centers` is the two-column page.
6. There is no new ENV. Hosts that passed `hide_access:` keep that option; faces still show for viewers.

### Upgrading to 0.56.10

Messages `0.56.10` turns the inbox card title into the inbox link and removes See all.

1. Install Messages `0.56.10`. There is no Messages migration.
2. The title uses `FlatPack::Link` with `data-turbo-frame="_top"`, the same href See all used. The footer is gone.
3. Drop unused `inbox_card.see_all` locale keys. No host call change. No new ENV.

### Upgrading to 0.56.9

Messages `0.56.9` shows Flatpack Empty State on an empty conversation, the same component as an empty My messages list.

1. Install Messages `0.56.9`. There is no Messages migration.
2. Empty-thread copy is unchanged (`inbox.empty_thread`, or `empty_thread:` on `Messages.to`).
3. Hosts that restyle Chat system messages for the empty thread should restyle Empty State instead.
4. There is no new ENV. No other host call change.

### Upgrading to 0.56.8

Messages `0.56.8` lets a mount hide Access UI without locking membership, and lets a host set empty-thread copy.

1. Install Messages `0.56.8`. There is no Messages migration.
2. Leave `hide_access` and `empty_thread` unset to keep previous screens.
3. Pass `hide_access: [:press]` (or `true` for every key on that `Messages.to`) to hide **+ Access** / avatars. Grants, `membership_locked`, and My messages are unchanged.
4. Pass `empty_thread: { title:, hint: }` with i18n keys or strings when the empty conversation should not use "Nothing here yet. Write the first line." Hint is optional. Put host copy in the host locales. Messages does not ship press-center empty text.

### Upgrading to 0.56.7

Messages `0.56.7` replaces the My messages "Nothing here yet." line with Flatpack Empty State.

1. Install Messages `0.56.7`. There is no Messages migration.
2. Add `inbox.empty` ("No messages"), `inbox.empty_unread` ("No unread messages right now"), and `inbox.empty_hint` to each translated locale. Dummy French currently keeps the English strings.
3. Hosts that want the close X must pass `return_to`. Page nav no longer hard-codes the host root as a close target.
4. There is no new ENV. No other host call change.

### Upgrading to 0.56.6

Messages `0.56.6` limits guest public contact by client address, before an account is created or a code email is sent.

1. Install Messages `0.56.6`. Run `db/migrate/20261211120000_create_recording_studio_messages_public_contact_ip_attempts.rb`. The table is `recording_studio_messages_public_contact_ip_attempts`.
2. Leave `public_contact_ip_rate_limit` and `public_contact_ip_rate_window` unset for 3 guest starts per hour per client address, or set them. Signed-in sends are not counted. The mount cap (`public_contact_rate_limit`) is unchanged.
3. Add `errors.public_contact_ip_rate_limited` ("Too many messages from your network. Please try again later.") to each translated locale.
4. The count uses `request.remote_ip` only. This gem does not read `X-Forwarded-For` or `CF-Connecting-IP`. The host decides which proxies to trust (`config.action_dispatch.trusted_proxies`). A host behind Cloudflare must trust that proxy so `remote_ip` is the visitor, not the edge.

### Upgrading to 0.56.5

Messages `0.56.5` keeps a failed verification-code email on the public contact form.

1. Install Messages `0.56.5`. There is no Messages migration.
2. If mail delivery fails while sending the code, the form renders again in the `public_contact_<mount id>` frame with "We couldn't send your verification code. Please try again." The name, email, and message stay filled in. The same email can be submitted again.
3. There is no new ENV. No host call change.

### Upgrading to 0.56.4

Messages `0.56.4` keeps the inbox card See all link and each card row on `data-turbo-frame="_top"`.

1. Install Messages `0.56.4`. There is no Messages migration.
2. A dashboard widget frame does not contain the message center. See all and the card rows leave that frame. The href and the label stay the same. No host call change.
3. There is no new ENV.

### Upgrading to 0.56.3

Messages `0.56.3` makes the inbox card See all link open the full inbox, including when the card sits inside a surrounding turbo-frame.

1. Install Messages `0.56.3`. There is no Messages migration.
2. See all sets `data-turbo-frame` to `_top`. The href and the label stay the same. No host call change.
3. There is no new ENV.

### Upgrading to 0.56.2

Messages `0.56.2` uses one public contact partial for the web page and for an MCP Apps / MCP UI widget.

1. Install Messages `0.56.2`. There is no Messages migration.
2. Include `RecordingStudioMessages::PublicContactMcpHelper` on the widget host. Render `public_contact_mcp_form(mcp_form:, mcp_record_id_key:)`. That is the same `_form.html.erb` as the public page. The widget has no Messages mount at render time. Pass the host's form name and the `$record` id key. Optional `mcp_form_class:` and `mcp_label_class:` keep the host's CSS hooks. `id` and `tag_token` come from `$record`.
3. Leave the public web `public_contact_form(mount)` call as it is.
4. There is no new ENV.

Presskits call:

```erb
<%= public_contact_mcp_form(
      mcp_form: "contact_press_center",
      mcp_record_id_key: "press_center_id",
      mcp_form_class: "presskits-mcp-card-contact",
      mcp_label_class: "presskits-mcp-card-contact-id"
    ) %>
```

### Upgrading to 0.56.1

Messages `0.56.1` makes the message center picker back control use browser history. The host root is the fallback when there is no in-app history. The close control still goes home. The tooltip is Back.

1. Install Messages `0.56.1`. There is no Messages migration.
2. Add `recording_studio.messages.page_nav.back` ("Back") to each translated locale. English ships with the gem. `page_nav.home` stays in the locale file and is no longer used by the picker.
3. The gemspec floor stays `flat_pack >= 0.1.349`.

### Upgrading to 0.56.0

Messages `0.56.0` shows a pending bubble as soon as you send, then replaces that bubble when the Turbo Stream returns. Quick sends go out in order. A repeated `client_token` does not write a second message.

1. Install Messages `0.56.0`.
2. Run `db/migrate/20261209193000_add_client_token_to_recording_studio_messages.rb`. It adds nullable `client_token` on `recording_studio_messages` and a unique index. Existing rows stay null.
3. Add `recording_studio.messages.composer.sending` ("Sending") to each translated locale. English ships with the gem.
4. A send that includes `client_token` replaces `pending-<token>` and does not replace the message list. A send without that token still replaces the list and the composer.
5. There is no new ENV. `client_token` is optional on `send_message`.

### Upgrading to 0.55.2

Messages `0.55.2` puts a Flatpack tooltip on the round unread filter. The text is "Show unread only" until the filter is on, then "Show all". The button still uses that string as its accessible name.

1. Install Messages `0.55.2`. There is no Messages migration.
2. Reload the message center. The gemspec floor stays `flat_pack >= 0.1.349`.

### Upgrading to 0.55.1

Messages `0.55.1` pins Flatpack `v0.2.32`. The conversation header title fills the free width, and a long name ends in an ellipsis. A rounded composer stays a one-line pill. Wrapped text softens the corners and grows the padding so lines are not clipped. The + and send controls sit on the last line.

1. Install Messages `0.55.1`. There is no Messages migration.
2. Pin Flatpack `v0.2.32`. Reload Flatpack CSS and JavaScript. Do not rebuild Tailwind. Do not rerun `flat_pack:install`.
3. The gemspec floor stays `flat_pack >= 0.1.349`.

### Upgrading to 0.54.1

Messages `0.54.1` sends a composer message once. A second Enter while that post is in flight does not post again. A rejected turbo-stream send returns `422` and leaves the draft in the field. The message field uses Flatpack `fp-scrollbar-hidden`, so a long draft still scrolls and the bar stays hidden.

1. Install Messages `0.54.1`. There is no Messages migration.
2. A turbo-stream client that expected a redirect when a send was rejected now gets `422` and a stream that updates `conversation-<id>-composer-error`.
3. An HTML send still redirects and shows the alert.
4. Picked images preview as 64px thumbnails. Sent attachments are unchanged.

### Upgrading to 0.54.0

Messages `0.54.0` lets a host pass `titles:` to `Api.place` so MCP docs and `openapi.json` show those titles. Defaults stay the same.

1. Install Messages `0.54.0`. There is no Messages migration.
2. `titles:` is optional. Omit it to keep the current titles.
3. Keys are action names (`contact`, `list_conversations`, `rename_group`), not tool names. An unknown key raises `RecordingStudioApi::ConfigurationError` at placement.

```ruby
RecordingStudioMessages::Api.place(
  api: :public,
  at: :press_center_messages,
  mount: { recordable_type: "PressCenter", key: :inbox },
  preset: :press_center,
  titles: {
    contact: "Send a Message",
    list_conversations: "List messages",
    rename_group: "Rename Message Label",
    mark_read: "Mark Message as Read",
    unread_count: "Count unread messages"
  }
)
```

### Upgrading to 0.53.0

Messages `0.53.0` shows picked images and files in the composer before send. The form still posts multipart. Attachment import during send runs inside the `:send_message` trusted write.

1. Install Messages `0.53.0`. There is no Messages migration.
2. Add `recording_studio.messages.composer.remove_file` ("Remove") to each translated locale.
3. No other host change is required. A write policy that allows attachment records only while `trusted_write_context` is `:send_message` now allows that import. A policy that already allows other recordable types keeps the same sends.

### Upgrading to 0.52.1

Messages `0.52.1` shows the core page nav back chevron on My Messages, a message center inbox, and the message center picker.

1. Install Messages `0.52.1`. There is no Messages migration.
2. Pin Flatpack `v0.2.30`. Chat bubbles then show an apostrophe once. The gemspec floor stays `flat_pack >= 0.1.349`.
3. Plain My Messages conversations still hide the people list and host panel hooks. The back chevron stays. The close control still goes to the host root.

### Upgrading to 0.52.0

Messages `0.52.0` loads the public contact form into the dialog with the page. Each dialog uses its own frame id.

1. Install Messages `0.52.0`. There is no Messages migration.
2. Hosts that call `public_contact_modal` need no change.
3. Hosts that render their own contact frame can call `public_contact_modal_frame(mount, introduction:, submit_label:, tag_token:, source_token:)` and set the button's `data-turbo-frame` to `public_contact_mount_frame_id(mount)`. A frame that stays `public_contact` still works. The frame loads immediately, including while the dialog is hidden.

### Upgrading to 0.51.1

Messages `0.51.1` opens a dashboard inbox card row as a full page. The My messages list and a message center list still update in place.

1. Install Messages `0.51.1`. There is no Messages migration.
2. No host change is required.

### Upgrading to 0.51.0

Messages `0.51.0` adds `contact` to the `:press_center` preset and a shared public-contact rate limit.

1. Install Messages `0.51.0`. Hosts need `recording_studio_api` >= `1.28.0`. The contact endpoint uses `target: :public_published`. Hosts must set `config.root_type` on each API (required since API 1.26). Hosts must remove `api_management_authorization_required`. The dummy sets `config.root_type` to `"Workspace"`.
2. Run `db/migrate/20261208120000_create_recording_studio_messages_public_contact_sends.rb`. Dependents such as featured_in must install this version and run that migration. The table is `recording_studio_messages_public_contact_sends`.
3. Leave `public_contact_rate_limit` and `public_contact_rate_window` unset for 5 messages per hour per press center mount, or set them.
4. Place `contact` with the `:press_center` preset. Register `RecordingStudioApi.register_public_target_check` for the published parent type. Recipients stay on `public_contact_recipient_resolver`.

### Upgrading to 0.50.1

Messages `0.50.1` preloads the latest message's events and actors for inbox rows. Titles, previews, senders, unread dots, and avatars stay the same. A longer inbox does not add a query per row.

1. Install Messages `0.50.1`. There is no Messages migration.
2. No host change is required.

### Upgrading to 0.50.0

Messages `0.50.0` adds a 200 JSON response schema to every messages API action placed with `RecordingStudioMessages::Api.place`. Tool names, paths, inputs, and access stay the same.

1. Install Messages `0.50.0`. There is no Messages migration.
2. No host change is required. Bump the pin to see those schemas in OpenAPI and MCP docs.

### Upgrading to 0.49.0

Messages `0.49.0` lets `send_message` name who is notified, moves that fan-out into an ActiveJob, and adds optional send hooks on `Messages.to`.

1. Install Messages `0.49.0`. There is no Messages migration.
2. Pass `recipients:` as a list of actors when the caller already knows who should hear the line. Each person is kept only when they still have Accessible `:view`. The sender is never notified. Omit `recipients:` (or pass `nil`) for the previous behavior. Pass `[]` to notify nobody. An empty list does not fall back to everyone with view and does not enqueue the notify job.
3. Run an ActiveJob backend and a worker. The request enqueues `NotifyGrantedActorsJob` after commit unless the resolved list is empty. If enqueueing fails, the line still saves and the failure is logged.
4. Optional `recipients:` and `after_send:` on `Messages.to` run on every send (composer `MessagesController#create`, API, MCP). The mount `recipients:` callable is notify-only and does not change `create_group` grants. The chat partial posts to that action, which calls `RecordingStudioMessages.send_message`. Omit the callables to keep previous send behavior.

### Upgrading to 0.48.1

Messages `0.48.1` loads fewer rows for the inbox, mark read, and the message center list. The lines and labels people see stay the same.

1. Install Messages `0.48.1`. There is no Messages migration. The inbox latest-message query uses Postgres `DISTINCT ON`.

### Upgrading to 0.47.2

Messages `0.47.2` drops start-tool wording from Press Center MCP copy when `create_group` is not placed. Tool names are unchanged. Support stays the same.

1. Install Messages `0.47.2`. There is no Messages migration.
2. Place `:press_center` without `create_group` when that server should not start conversations. MCP send copy then omits "Use X to start one." MessageGroup type copy omits "or start one with Start conversation."
3. Leaving `create_group` placed and omitting the tool from MCP `include_tools` still advertises that start wording. Messages does not see that list.

### Upgrading to 0.47.1

Messages `0.47.1` titles the Press Center `reply_message` tool "Reply to message". The advertised tool name is still `reply_message`. Support stays "Reply".

1. Install Messages `0.47.1`. There is no Messages migration.

### Upgrading to 0.47.0

Messages `0.47.0` registers notice copy on the notification type. Notifications `0.25.0` rejects `title_key:` and `body_key:` on `notify`, `notify_each`, and `notify_fan_out`.

1. Drain queued notify and fan-out jobs before you deploy. A queued job that still sends `title_key:` raises.
2. Install Messages `0.47.0` and Notifications `0.25.0` together. If the host loads Users, install Users `0.47.0` in the same deploy. Users `0.47.0` needs Notifications `0.25.0` for lockout notices. Set `config.mail_from` or the host mailer default. Move the host `rack` pin to `3.2.9` or newer. There is no Messages migration and no data migration.
3. In every translated locale, add `notices.title`, `notices.staff_body`, and `notifications.message_received.trigger`, `notifications.message_received_personal.trigger`, and `notifications.message_received_staff.*`. Delete `notices.personal_title`, `notices.personal_title_named`, `notices.workspace_title`, and `notices.workspace_title_named`. The title is now the fixed sentence "New message".
4. A host that registers `:message_received` itself must pass `title_key:`, `body_key:`, `trigger_key:`, `params:`, and `sample_params:`.

`send_message` and `create_group` take an optional `notification_type:`. Register that type with Notifications first. Declare `params: [:conversation, :body]` and a covering `sample_params`. Messages notifies with those params and does not pass `title_key:` or `body_key:`. Omit the argument and each audience keeps the Messages type. A type filed on `admin_notification_root` stays `:message_received_staff` and still omits the line. Use `scope: :optional_root` when the same type must cover people who can open the workspace and people who only have the conversation. A `:global` type drops the workspace root for both. A `:root` type raises for people who are not filed on the conversation root.

### Upgrading to 0.46.0

Messages `0.46.0` advertises the Press Center send tool as `<at>_reply_message`. The internal action stays `send_message`. `<at>_send_message` is gone.

1. Install Messages `0.46.0`. There is no Messages migration.
2. Point MCP and API clients at `<at>_reply_message`. Support stays `reply`. My Messages stays `send_my_message`.

### Upgrading to 0.45.2

Messages `0.45.2` titles the My Messages `send_my_message` tool "Reply to message". The tool name is still `send_my_message`.

1. Install Messages `0.45.2`. There is no Messages migration.

### Upgrading to 0.45.1

Messages `0.45.1` titles Press Center `send_message` **Reply**, matching Support. The tool name stays `send_message`. `start_conversation` stays. There is no Messages migration.

### Upgrading to 0.45.0

Messages `0.45.0` stores notification copy as translation keys. Notifications `0.23.0` rejects `label:`, `description:`, `title:`, and `body:`.

1. Install Messages `0.45.0` and Notifications `0.23.0` together. There is no Messages migration.
2. Run `bin/rails generate recording_studio_notifications:migrations`, then `bin/rails db:migrate`. Migration `20261203010000` deletes every notification, delivery, and reply. Preference rows stay. `down` raises `ActiveRecord::IrreversibleMigration`. This is a pre-launch cutover. Saved sentences cannot become keys.
3. Add `notices.body: "%{body}"` under `recording_studio.messages` in every host locale that translates this gem. The four title keys stay. Named titles still interpolate `%{conversation}`.

### Upgrading to 0.44.0

Messages `0.44.0` reads the remaining customer-facing strings from `config/locales/en.yml`.

1. Install Messages `0.44.0`. There is no Messages migration.
2. Copy the new `recording_studio.messages` keys into each host locale: `notifications.*`, `notices.workspace_title`, `notices.workspace_title_named`, and the `one` / `other` forms of `inbox_card.unread`, `panel.seen_by`, and `errors.unknown_recipient`.
3. Delete these keys if a host locale copied them. Nothing in the gem reads them: `contact.code`, `contact.next`, `contact.resend`, `contact.verify_intro`, `errors.already_sent`, `errors.code_mismatch`, `flashes.code_resent`.
4. Leave `config.message_center_*` unset when that copy should follow the locale. A configured string is the same in every language. YAML is how you translate the picker.
5. Seen-by and unknown-recipient names are joined with `to_sentence`. Two unknown people now read "aren't" in English. Translate `support.array` connectors in the host locale. The gem does not ship those connectors.

### Upgrading to 0.43.0

Messages `0.43.0` adds the message center picker. See Message center picker above.

1. Install Messages `0.43.0`. There is no Messages migration.
2. Call `message_center_picker` where the button should sit.
3. Register mount keys that need a name, icon, hint, link, or access check. Unregistered mounts still show.

### Upgrading to 0.42.1

Messages `0.42.1` hides the inbox card until a conversation has a message.

1. Install Messages `0.42.1`. There is no Messages migration.
2. Placeholder groups with no messages stay on the message center. They no longer show the dashboard card or an empty row.
3. The card appears again when one of those conversations has a message.

### Upgrading to 0.42.0

Messages `0.42.0` adds a read-only Message centers section for site admins. See Admin above.

1. Install Messages `0.42.0`. There is no Messages migration.
2. Add `section :message_centers` on the admin root. Only site admins see it.
3. Leave access, public contact, and membership lock on the messages capability. The screens read those options. They do not edit them.

### Upgrading to 0.41.2

Messages `0.41.2` names API conversations from `subject` or `title`, or from the people you add, and refuses unknown recipients by name.

1. Install Messages `0.41.2`. There is no Messages migration.
2. Pass `subject` or `title` on start conversation for a chosen name. With neither, the name is the recipients' display names.
3. An unknown, invalid, or unauthorized recipient returns 422 and names that person. The conversation is not created. A start with no recipients, or recipients ignored because the mount has no `contacts:`, is unchanged.

### Upgrading to 0.41.1

Messages `0.41.1` keeps support-center threads off My Messages, and lets press-center start work when the mount has no contacts list.

1. Install Messages `0.41.1`. There is no Messages migration.
2. My Messages list and unread count omit conversations on a `membership_locked` mount. RS Support still lists those threads.
3. If press-center Messages has no `contacts:`, send `body` on start conversation. Recipients stay required on mounts that declare `contacts:`.

### Upgrading to 0.41.0

Messages `0.41.0` makes start conversation require the people and the first message, the same as the web form.

1. Install Messages `0.41.0`. There is no Messages migration.
2. Send `recipients` and `body` on `<at>_start_conversation`. A missing or empty `recipients` list returns 422 `Pick who this goes to.` A missing `body` returns 422 `Write a message.` Nothing is created.
3. `:support` open request still accepts a title alone. Send `recipients` and `body` together when that request adds people. A body with no recipients returns 422.
4. `list_my_messages` lists the actor's conversations across every message center. `<at>_list_conversations` lists one press center. Each description names the other.

Public contact and `create_group` without `recipients:` still open a title-only group. Hosts that already place `:press_center` or `:my_messages` keep those tool names.

### Upgrading to 0.40.0

Messages `0.40.0` adds My Messages tools for the personal inbox. The inbox is one list of every conversation the current actor was added to, across message centers. It is not a new message type.

1. Install Messages `0.40.0`. There is no Messages migration.
2. Place the inbox on the API that should expose it. Omit `mount`. `at` is the path segment. The tool names stay fixed.

```ruby
RecordingStudioMessages::Api.place(
  api: :public,
  at: :my_messages,
  preset: :my_messages
)
```

3. When the host exposes MCP, add the tool names to `include_tools`. Placing the surface registers the endpoints. `McpCopy.tool_names` returns the press-center names and these five, for the APIs you placed.

```ruby
include_tools: [
  *RecordingStudioMessages::McpCopy.tool_names
]
```

The names are `list_my_messages`, `read_my_messages`, `send_my_message`, `mark_my_message_read`, and `count_unread_my_messages`. List, read, mark read, and the unread count need `:view` on that conversation. Send needs `:edit`. The unread count is the HTML inbox badge for that same actor. Nothing is placed on a host by default. Hosts that already place `:press_center` keep those tool names.

### Upgrading to 0.39.0

Messages `0.39.0` registers named Recording Studio MCP tools for press-center message endpoints.

1. Install Messages `0.39.0`. There is no Messages migration.
2. Pin Recording Studio MCP `0.45.2` or newer when the host exposes MCP. Messages does not add an MCP gemspec dependency.
3. Keep placing `:press_center` on the same API as today (`:public` or `:operations`). Tool names stay the endpoint names. The OpenAPI tag is **Press Center Messages**. Endpoints set `tag.group` Press Center, used by MCP tool docs.
4. Messages still does not place endpoints on its own. The Support gem still owns `:support`. Those endpoints are not MCP tools here.

### Upgrading to 0.38.1

Messages `0.38.1` keeps an open My Messages conversation on the sidebar when that conversation is older than the first page.

1. Install Messages `0.38.1`. There is no Messages migration.

The open conversation is the first sidebar row, and that row is the current page. The rest of the first page stays under it. The index and a mount message center are unchanged.

### Upgrading to 0.38.0

Messages `0.38.0` gives a personal new-message notice to someone who can open a conversation and cannot view its workspace.

1. Install Messages `0.38.0`. There is no Messages migration. The gemspec still accepts Notifications `>= 0.18.0`.
2. Personal notices need Notifications `0.21.1` or newer. On an older Notifications, every recipient still gets `:message_received` under the workspace root, the same as `0.36.0`.
3. Guests have their own settings for **Your messages** (`:message_received_personal`). Workspace members keep `:message_received`. Registering `:message_received` again does not change the personal type or its reply handler.
4. Email is on for the personal type only when an email channel is already registered. Otherwise the default stays in-app. In-app is always available.

The notice opens that conversation in My Messages. A person who cannot view the workspace sees a plain panel: no people list and no host panel hooks. The page nav stays, and that conversation's back link returns to My Messages. The list still names the place they wrote to.

### Upgrading to 0.37.0

Messages `0.37.0` moves the development and dummy pins to Recording Studio `7.8.0` and Flatpack `0.2.0`. Gemspec floors are unchanged. There is no Messages migration. Notifications stays on `v0.21.1`.

1. Install Messages `0.37.0`.
2. Hosts MUST run the Recording Studio 7.4, 7.5, and 7.7 migrations if they have not.
3. flat_pack 0.2.0 is supported; hosts moving to 0.2 must remove the manual `flat_pack/heroicons` importmap pin and any `flat-pack--icon` controller registration.

### Upgrading to 0.36.0

Messages `0.36.0` posts a reply to a new-message notice back into that conversation.

1. Install Messages `0.36.0`. There is no Messages migration. The gemspec still accepts Notifications `>= 0.18.0`.
2. Pin Notifications `v0.20.0` or newer. Run `bin/rails generate recording_studio_notifications:migrations`, then `bin/rails db:migrate`. Notifications `0.21.0` and `0.21.1` add no migration of their own.
3. Opt `:message_received` into `:email` for the people who should get mail. The default stays in-app.
4. Inbound mail is handled outside this gem. Messages posts the body and file blobs it is given.

A guest who can view the conversation, and not the workspace root, can reply when Notifications is `0.21.1` or newer. On an older Notifications, a reply works for anyone who can view the root the notice is filed on. On Notifications older than `0.20.0`, Messages does not register a reply handler and does not pass `thread_key:`. Sending stays as it was in `0.35.0`.

### Upgrading to 0.35.0

Messages `0.35.0` can pass a signup source into Recording Studio Users `0.39.0` when a signed-out visitor creates an account through public contact.

1. Install Messages `0.35.0`. There is no Messages migration. Users stays out of the gemspec. Public contact keeps working on the Users you already run. Pin `recording_studio_user` `0.39.0` or newer only when you want the signup source and the `registration.completed` event.
2. Pass `source:` on `public_contact_form`, `public_contact_modal`, or `begin_public_contact`. Omit it and the request matches `0.34.0`. On Users `0.39.0` a new signup still emits `registration.completed` with `method: :otp`.
3. The code step no longer shows a terms checkbox. Users `0.36` collects signup consent through `signup_notice_partials` and `after_registration`. A new address can finish the code and send without ticking a box. This gem does not record that acceptance.
4. A resend in the first minute after the code is sent now waits. Users shares one account cooldown between send and resend.

```erb
<%= public_contact_form(mount, source: { campaign: "spring" }) %>
```

### Upgrading to 0.33.0

Messages `0.33.0` does not register API endpoints. The host places each surface, and Messages keeps the handlers, the access checks, and the response shape.

1. Install Messages `0.33.0`. There is no Messages migration.
2. Remove clients of the old paths. `conversations/:id/...`, `message_centers/:id/...`, `unread_count`, and the `messages_*` names are gone. The first `place` on an API registers `Message`, `MessageGroup`, and `MessageMount` as show-only, so create, update, and destroy stay off.
3. Place a surface for each message center you want on an API. `at` is the path segment. `mount` is a proc or a message-center key when there is one mount, or a parent recordable type and key when the path takes that parent's `:id`.

```ruby
RecordingStudioMessages::Api.place(
  api: :public,
  at: :support,
  mount: -> { support_mount_recording },
  preset: :support
)

RecordingStudioMessages::Api.place(
  api: :public,
  at: :press_centers,
  mount: { recordable_type: "PressCenter", key: :inbox },
  preset: :press_center
)
```

`place` takes `api:`, `at:`, `mount:`, `preset:`, `actions:`, `names:`, `descriptions:`, `titles:`, and `tags:`. A preset picks the actions, names, descriptions, titles, tags, and tag group. Pass `actions:` to keep a subset. Pass `names:`, `descriptions:`, `titles:`, or `tags:` to override those. Title keys are Catalog actions. Names and verb plus path must be unique on that API. `list`, `show`, `create`, `update`, `delete`, `capability_action`, and `describe` are reserved. `at` cannot be a recordable resource name, because the API dispatches that first segment as a resource and will not reach the placed endpoint. An unknown action, a reserved name, a resource-name segment, or a collision raises `RecordingStudioApi::ConfigurationError` before the endpoint is registered.

`:support` is open request, list my requests, read messages, reply, mark read, and unread count. `:press_center` adds rename and uses list, start, read, reply_message, rename, mark read, and unread count. `:support` tools use the Support group. `:press_center` tools use the Press Center Messages tag. Endpoints set `tag.group` Press Center, used by MCP tool docs. A placement with no preset and no `tags:` uses Message Center. On `:press_center`, send message is titled Reply to message, mark read is titled Mark conversation read, and unread count is titled Count unread conversations. On `:my_messages`, send is titled Reply in my messages and unread count is titled Count unread my messages. The advertised send tool name is `reply_message`. The internal action stays `send_message`. A singleton path looks like `support/conversations` and `support/conversations/:id/messages`. A parent path looks like `press_centers/:id/conversations`, and the conversation id is the `conversation_id` input because a path can carry only one `:id`. Start conversation requires `recipients` and `body`. A missing or empty recipient list returns 422 `Pick who this goes to.` A missing body returns 422 `Write a message.` `:support` open request still accepts a title alone.

Each placed action sets an OpenAPI 200 JSON response. The schema lists the fields that the handler returns: a conversation, a message, a list, an unread count, or the conversation after mark read. A field that can be null uses a type array that includes null. Each object sets `additionalProperties` to true.

When Recording Studio MCP is loaded, `McpCopy.register!` turns `:press_center` and `:my_messages` endpoints into named tools. `:support` stays off that list. `McpCopy.tool_names` returns the live names. Nothing is placed on a host by default.

```ruby
RecordingStudioMessages::Api.place(
  api: :public,
  at: :my_messages,
  preset: :my_messages
)

include_tools: [
  *RecordingStudioMessages::McpCopy.tool_names
]
```

`:my_messages` omits `mount`. The names are `list_my_messages`, `read_my_messages`, `send_my_message`, `mark_my_message_read`, and `count_unread_my_messages`. `at` only chooses the path, such as `my_messages/conversations`. `list_my_messages` lists that actor's conversations across every message center. A press center's `<at>_list_conversations` lists that one press center. Each description names the other.

A conversation from another message center is not found. Unread count uses the same conversations as the list for that message center, including access inherited on it.

The dummy places `:support` with a proc for the studio support mount, and `:press_center` at `press_centers` for each `Mailbox` inbox. `press_centers` is the path segment. The `:id` is the mailbox recording.

### Upgrading to 0.32.0

Messages `0.32.0` calls this surface a message center. The `:id` on list and create is still a `MessageMount`. Endpoint names stay `messages_list_conversations` and `messages_create_group`.

1. Install Messages `0.32.0`. There is no Messages migration.
2. Call `GET /recording_studio_api/api/v1/message_centers/:id/conversations` and `POST /recording_studio_api/api/v1/message_centers/:id/create_group`. There is no alias for the previous paths. The path table below uses the new paths.
3. Render `message_groups/message_center`. Pass `message_center_height_class` for the wrapper height. The panel frame id is `messages-message-center-panel`.

### Upgrading to 0.31.0

Messages `0.31.0` registers its API endpoints for Recording Studio API `0.26.0`. Conversation paths name a `MessageGroup`. Message center paths name a `MessageMount`. `mark_read` stays `:view`.

1. Install Messages `0.31.0`. There is no Messages migration. Recording Studio API stays out of the gemspec.
2. Pin Recording Studio API tag `v0.26.0`. Hosts on an older API must bump. API `1.0` needs Recording Studio `>= 7.1`. Stay on `0.26.0` with core 7.0.
3. The six `:id` handlers read `context.recording`. API resolves that recording and checks `required_role` before the handler. `unread_count` still checks `:view` on the access recording. A wrong type, a foreign id, or a trashed recording is 404.

### Upgrading to 0.30.2

Messages `0.30.2` refuses generic Message create and destroy, drops message text from notices filed on another root, and ignores an open `return_to`.

1. Install Messages `0.30.2`. There is no Messages migration.
2. `POST /recording_studio_api/api/v1/messages` and `DELETE /recording_studio_api/api/v1/messages/:id` now return `unsupported_action`. Send a line with `POST /recording_studio_api/api/v1/conversations/:id/send_message`. `GET /recording_studio_api/api/v1/messages/:id` still works for an actor who can view the line.
3. A `:message_received` notice filed on a root other than the conversation root has no message text. The title is still the conversation name. A notice filed on the conversation root still includes the truncated line.
4. Send `return_to` is kept only when it starts with one `/` and the next character is not `/` or `\`. Anything else, including `/\example.com`, sends the person back to the conversation.

### Upgrading to 0.30.1

Messages `0.30.1` is the same gem. The dummy pins Terms `v0.20.0`.

1. Install Messages `0.30.1`. There is no Messages migration.
2. Pin Terms tag `v0.20.0` if the host still checks out `v0.19.1` to rewrite the Moveable cap. `v0.20.0` allows Moveable `>= 5.0.0, < 6.0`.

### Upgrading to 0.30.0

Messages `0.30.0` requires Recording Studio 7.

1. Install Messages `0.30.0`. There is no Messages migration.
2. Pin Recording Studio `>= 7.0, < 8.0` and git tag `v7.0.0`. Copy core migration `20261114090000_add_root_recording_id_to_recording_studio_events` if `recording_studio_events.root_recording_id` is missing.
3. Pin Accessible `>= 0.44.0, < 1.0` (tag `v0.44.0`), Attachable `>= 0.28.0, < 1.0` (tag `v0.28.0`), Metrics `>= 0.9.0, < 1.0` (tag `v0.9.0`), and Notifications `>= 0.18.0, < 1` (tag `v0.18.0`). Attachable 0.28 needs API `v0.24.0`, Moveable `v5.0.0`, and Flatpack `v0.1.376`. Accessible 0.44 needs Trashable `v0.17.0`.
4. Create a root with `RecordingStudio.create_root_recording!(recordable, actor:)`. `root_recording_for` only finds an existing root and returns nil when there is none.
5. Set `config.authorize_write` and pass an actor on writes. A new root is authorized with `root_recording` nil. Do not set `allow_unauthorized_writes`.

### Upgrading to 0.29.0

Messages `0.29.0` turns a rejected Message or MessageGroup write into `RecordingStudioMessages::NotAuthorized`.

1. Install Messages `0.29.0`. There is no Messages migration.
2. When `config.authorize_write` returns false for those types, the service write raises `NotAuthorized` instead of `RecordingStudio::AuthorizationError`. Message center, rename, public contact, and API callers keep the denial they already show.

### Upgrading to 0.28.0

Messages `0.28.0` reads kept recordings through Recording Studio. It does not read `trashed_at`.

1. Install Messages `0.28.0`. There is no Messages migration.
2. Pin Recording Studio `>= 6.14.0` and git tag `v6.14.0`. Copy core migration `20261114090000_add_root_recording_id_to_recording_studio_events` if the host has not already.
3. Pin Accessible `>= 0.42.0, < 1.0` and git tag `v0.42.0`. Pin Trashable `v0.16.0`. Trashable registers the kept filter. Drop a host copy of that filter.

### Upgrading to 0.27.0

Messages `0.27.0` adds a trusted-write marker so a host write policy can allow Message and MessageGroup writes that come from this gem.

1. Install Messages `0.27.0`. There is no Messages migration.
2. Point `config.authorize_write` at `RecordingStudioMessages.trusted_write_context` for those two types. The README section "Trusted writes" shows a policy that allows them only while the marker is set, and that can reject `:rename_group`.

### Upgrading to 0.26.0

Messages `0.26.0` notifies everyone with effective access on an `:inherited` mount. `:members` mounts still notify direct grants only. People who only inherit still get no grant.

1. Install Messages `0.26.0`. There is no Messages migration.
2. Pin Accessible `>= 0.33.0, < 1.0` and git tag `v0.33.0`. `send_message` on an `:inherited` mount calls `RecordingStudioAccessible.actors_with_access`.

### Upgrading to 0.25.0

Messages `0.25.0` exposes send, list, read, and create on Recording Studio API, plus rename, mark read, and unread count. MCP uses that same registration. Generic Message create is not used, because it would skip `RecordingStudioMessages.send_message`.

1. Install Messages `0.25.0`. There is no Messages migration. Recording Studio API stays out of the gemspec.
2. Install and mount Recording Studio API in the host if you want the JSON surface:

```sh
bin/rails generate recording_studio_api:install
bin/rails generate recording_studio_api:migrations
bin/rails db:migrate
```

3. Turn on `:api_access_point` on roots that should hold API clients, and add `RecordingStudioApi::ApiClient` to `access_actor_types`. Recording Studio MCP needs no extra Messages code.
4. Access still matches the HTML screens: `:view` to list conversations, read a thread, mark read, and unread count; `:edit` to send, create a group, and rename. `create_group` still runs Accessible grants inside the existing helper. On a `:members` message center `CreateGroupPeople` requires `:admin`, so you need an admin API client. Public contact, ensure_mount, tags, composer, and membership lock stay off this surface. List `limit` is 1 through the HTML inbox size. A blank create title with no recipients is 422 at the API handler.

Messages 0.33.0 removed the fixed paths in this table. Place a surface instead. See Upgrading to 0.33.0.

| Verb | Path | Accessible role |
|---|---|---|
| POST | `/recording_studio_api/api/v1/conversations/:id/send_message` | `:edit` on the conversation |
| GET | `/recording_studio_api/api/v1/message_centers/:id/conversations` | `:view` on the message center |
| GET | `/recording_studio_api/api/v1/conversations/:id/messages` | `:view` on the conversation |
| POST | `/recording_studio_api/api/v1/message_centers/:id/create_group` | `:edit` on the message center |
| POST | `/recording_studio_api/api/v1/conversations/:id/rename_group` | `:edit` on the conversation |
| POST | `/recording_studio_api/api/v1/conversations/:id/mark_read` | `:view` on the conversation |
| GET | `/recording_studio_api/api/v1/unread_count` | `:view` on the access recording |
| GET | `/recording_studio_api/api/v1/message_groups/:id` | `:view` on the conversation |

### Upgrading to 0.24.1

Messages `0.24.1` follows Recording Studio Users `0.28.1` on the public contact code step.

1. Install Messages `0.24.1`. There is no Messages migration. Users stays out of the gemspec. Pin `recording_studio_user`, `~> 0.28.1`, tag `v0.28.1`. There is no Users migration.
2. The modal finish POST uses `csrf_token` from `recording_studio_user:signed_in`. A token from before that session rotation does not send the message.
3. When live signup terms are pending, a new address in the modal must tick the terms checkbox. Unticked, the account stays unfinished, nobody is signed in, and the message is not sent. Ticked, Users records acceptance with source `checkbox`. An existing account does not see the checkbox. The full page still uses Users' code screen.
4. Return tokens are url-safe. A token issued before this bump will not finish. Those tokens expire within 15 minutes.

### Upgrading to 0.24.0

Messages `0.24.0` sends public contact codes through Recording Studio Users `0.28.0`. This gem no longer draws the code form.

1. Install Messages `0.24.0`. There is no Messages migration. Users stays out of the gemspec. Pin `recording_studio_user`, `~> 0.28.0`.
2. Turn on Users `otp_enabled`, `otp_login_enabled`, and `otp_registration_enabled`. A new address cannot get a code unless OTP registration is on. An existing confirmed account cannot get a code unless OTP login is on. When registration is off, the visitor sees "Public contact needs Recording Studio Users email codes." and no account is created.
3. `public_contact_sign_in_after_verification` is a deprecated no-op. A verified code always signs the person in. A wrong code signs nobody in. Leave the setting or delete it.
4. Signed-out `begin_public_contact` requires `request:`. Stop calling `submit_code!` and `resend!`. Stop posting to `/public_contact/verify` and `/public_contact/resend`.
5. An unconfirmed password address has to confirm through the host's normal confirmation first. Public contact will not confirm that account.
6. `public_contact_success_redirect_url` still replaces the sent-screen button. With no redirect, a verified sender sees "View conversation" because they are signed in.

### Upgrading to 0.23.0

Messages `0.23.0` adds an optional New message flow on a mount. Existing message centers stay unchanged until you declare `contacts:`.

1. Install Messages `0.23.0`. There is no Messages migration.
2. On each type that should offer New message, pass `contacts:` to `Messages.to`. The callable receives `actor:`, `mount:`, and `query:` and returns actors. A blank query is the allowlist create re-checks.
3. Keep calling `create_group(mount, title:, actor:)` for quiet creates. Pass `recipients:` and `body:` only when someone is starting a conversation with people.
4. Seen faces under a line omit that line's author. `seen_by` and read cursors still include them. Unread is unchanged. `Sent` and seen faces render under the viewer's own last message only. Received lines keep the hover timestamp.

### Upgrading to 0.22.0

Messages `0.22.0` adds `access:` on `Messages.to`. Existing mounts stay `:members`. Conversations you already granted stay granted. There is no migration.

1. Install Messages `0.22.0`.
2. On a message center under an owner root, add `access: :inherited` to that type's `Messages.to`. Leave a shared membership message center on the default.
3. Keep calling `create_group(mount, title:, actor:, tags:)`. Pass `admin:` only on `:members` when someone other than the creator should own the conversation. `:inherited` ignores `admin:` and writes no staff grant.
4. Public contact on `:inherited` no longer needs an opener. The resolver may return no one. It only drives `:message_received` notices. The sender still gets a direct `:edit` grant, so they see the thread in `/my_messages`. Team members who only inherit access do not.

### Upgrading to 0.21.0

Messages `0.21.0` adds composer actions, typed recording references, and safe URL auto-linking. Conversation message centers, unread cursors, seen faces, and the v0.17–v0.19 host slots stay as they are.

1. Install Messages `0.21.0`.
2. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
3. Pin `app/javascript/recording_studio_messages/controllers` in the host importmap (`under: "controllers/recording_studio_messages"`).
4. Pin Flatpack git tag `v0.1.349` and rebuild Tailwind. The gemspec floor is `flat_pack >= 0.1.349`.
5. Call `register_composer_action` from a host or gem initializer when you need a + item. Use `src:` for search and pickers. Leave actions unregistered to keep the upload-only + menu. Call `register_message_embed` only when a typed card should replace LinkCard. Auto-linking still runs.

The migration creates `recording_studio_message_references` (`message_recording_id`, `target_recording_id`, unique pair). Tags never grant access. Accessible does not learn about Messages.

### Upgrading to 0.20.1

Messages `0.20.1` leaves the conversation list header without a mount name. The unread toggle, host toolbar slot, and open conversation title stay as they are.

1. Install Messages `0.20.1`. No new migration on top of 0.20.0.
2. Mount message centers and `/my_messages` no longer put a name in that list header. Page titles are unchanged.
3. Define `messages_list_header_title(mount:, actor:)` when the host wants a name there. `mount` is nil on `/my_messages`. Leave it undefined to keep the header as controls only.

```ruby
def messages_list_header_title(mount:, actor:)
  return if actor.blank?
  return messages_t("inbox.my_title") if mount.blank?

  messages_inbox_title(mount)
end
```

### Upgrading to 0.20.0

Messages `0.20.0` keeps bubble times in the DOM and shows them on hover, tap, or focus. A `Chat::DateDivider` with the clock sits between consecutive lines when the gap is more than 15 minutes, in addition to the existing day breaks. Last-line status is `Chat::SentAt` until someone else has read it, then the seen faces move into the group `status` slot. The v0.17 header hooks, v0.18 rename, and v0.19 toolbar/unread stay as they are.

1. Install Messages `0.20.0`. No new migration on top of 0.19.0.
2. Pin Flatpack git tag `v0.1.347`. The gemspec floor is `flat_pack >= 0.1.347`. Reload Flatpack CSS. The timestamp clip lives in kit CSS, so do not rebuild Tailwind for it. Rebuild only if the host is still on a Flatpack older than `v0.1.346` that lacked the bubble radius tokens.
3. `pin_all_from` on Flatpack controllers already loads `flat-pack--chat-timestamp-reveal`. If the host copied `build_stimulus.js`, register `ChatTimestampRevealController` as `flat-pack--chat-timestamp-reveal`.
4. Leave `time_break_after` unset to keep the 15-minute gap. Set `RecordingStudioMessages.configure { |c| c.time_break_after = 20.minutes }` (or `20` for 20 minutes) to change it.

```ruby
RecordingStudioMessages.configure do |config|
  config.time_break_after = 15.minutes
end
```

### Upgrading to 0.19.0

Messages `0.19.0` filters a mount inbox to unread conversations and opens the list header as a host toolbar slot. The v0.17 panel header hooks, the v0.18 rename, unread cursors, and seen faces stay as they are.

1. Install Messages `0.19.0`. No new migration on top of 0.18.0.
2. Mount message centers and `/my_messages` both show the round unread toggle above the conversation list. `/my_messages` still shows the unread badge next to it.
3. Define `messages_list_toolbar(mount:, actor:)` when the host needs a control beside that toggle. Check Accessible in the host. Messages does not. `mount` is nil on `/my_messages`.

```ruby
def messages_list_toolbar(mount:, actor:)
  return unless mount&.recordable&.key.to_s == "support"
  return unless RecordingStudioAccessible.authorized?(
    actor: actor,
    recording: mount.parent_recording,
    role: :view
  )

  render "support/new_conversation", mount: mount, actor: actor
end
```

`viewable_group_recordings(..., unread: true)` is the same filter the mount toggle uses. `after:` and `limit:` still page that list.

### Upgrading to 0.18.0

Messages `0.18.0` lets people with Accessible edit access rename the open conversation from the panel header. The name is still `MessageGroup#title`. Sending, unread cursors, seen faces, and the v0.17 header hooks stay as they are.

1. Install Messages `0.18.0`. No new migration on top of 0.17.1.
2. Use Flatpack `>= 0.1.346` (`InlineEdit`). Hosts already on the 0.17.1 pin are fine.
3. Pin `flat_pack/copy` next to the existing Flatpack controller pins. Without it, clicking the name does nothing.
4. People with `:edit` or stronger click the name, type, and save on blur or Enter. `:view` still sees a plain title. Tags never grant access.

`rename_group(group_recording:, title:, actor:)` is the same write the panel uses. It strips whitespace, requires a name, caps it at 120 characters, and revises the conversation.

```ruby
RecordingStudioMessages.rename_group(
  group_recording: group,
  title: "Studio help",
  actor: current_actor
)
```

### Upgrading to 0.17.1

Messages `0.17.1` pins Flatpack `v0.1.346` so rounded chat bubbles use `--chat-message-radius`, `--chat-message-padding-x`, and `--chat-message-padding-y`. Default theme bubbles stay as they were. Conversation message centers, unread cursors, and seen faces stay as they are.

1. Install Messages `0.17.1`. No new migration on top of 0.17.0.
2. Pin Flatpack git tag `v0.1.346`. Gemspec floor stays `flat_pack >= 0.1.331`.
3. Rebuild host Tailwind.

### Upgrading to 0.17.0

Messages `0.17.0` adds three overridable panel helpers. Conversation message centers, unread cursors, and seen faces stay as they are.

1. Install Messages `0.17.0`. No new migration on top of 0.16.0.
2. Leave the helpers undefined if the open conversation header should stay as it is.
3. Define a helper with the same name when the host needs a control in that slot. Check Accessible in the host. Messages does not.

```ruby
def messages_panel_right_header(group_recording, actor:, mount:)
  return unless mount&.recordable&.key.to_s == "support"
  return unless RecordingStudioAccessible.authorized?(
    actor: actor,
    recording: ticket_for(group_recording),
    role: :view
  )

  render "support/ticket_status", group_recording: group_recording, actor: actor
end
```

`ticket_for` is host code. This gem has no ticket type.

### Upgrading to 0.16.0

Messages `0.16.0` can show who has caught up to the latest line. Unread cursors, `#show` mark-read, and tags stay as they are. The check mark next to every timestamp is gone.

1. Install Messages `0.16.0`. No new migration on top of 0.15.0.
2. Leave `read_receipts` off (the default) if seen faces should stay hidden.
3. Set `RecordingStudioMessages.configure { |c| c.read_receipts = true }` to show up to three `Avatar` faces in the last group's `status` slot, then `+N`. Earlier lines have none. Flatpack `AvatarGroup` always overlaps, so the row is a `Cluster` of `Avatar`s instead. When nobody else has caught up, that slot is `Chat::SentAt`.

`seen_by(group_recording:, viewer:)` is the same lookup the thread uses. A reader counts when `last_read_message_recording_id` is the latest message, or `last_read_at` is at least that message's time. It only includes people who currently have a ranked Accessible grant on that conversation. Tags never grant access. Opening a conversation still marks that person read on `#show` only. Other open windows pick up new faces on the next render.

```ruby
RecordingStudioMessages.configure do |config|
  config.read_receipts = true
end

RecordingStudioMessages.seen_by(group_recording: group, viewer: current_actor)
```

### Upgrading to 0.15.0

Messages `0.15.0` stores a private read cursor per person per conversation. Sending, delivery, and conversation shape are unchanged. Existing public methods keep the same arguments. Unread is a fact table, not a recording.

1. Install Messages `0.15.0`.
2. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
3. Link `unread_count(actor:)` to a nav badge when you want a number. `/my_messages` already shows a row dot when unread, a round unread filter, and `messages-unread-badge`. An explicit conversation open updates that row's avatar and the badge over Turbo. It does not remount the list.

The migration creates `recording_studio_message_reads` and backfills current membership as read (`last_read_at = last_message_at`) in batches. After that, a conversation is unread when someone else sends, until that person opens it (`#show`). A `/my_messages` row click requests a Turbo stream. The stream marks the conversation read, then updates that row's unread avatar and `messages-unread-badge`. A turbo-frame open still marks read. Opening the index does not mark the auto-selected conversation read. Opening a conversation also marks that person's unread `:message_received` notices for it. Notifications does not depend on Messages.

Read state is private until the host sets `read_receipts`.

```ruby
RecordingStudioMessages.unread_count(actor: current_actor)
RecordingStudioMessages.my_group_recordings(actor: current_actor, unread: true, limit: 50)
RecordingStudioMessages.mark_read(group_recording: group, actor: current_actor)
RecordingStudioMessages.unread?(group_recording: group, actor: current_actor)
```

### Upgrading to 0.14.0

Messages `0.14.0` lets the public contact popup carry the same tag hash as `begin_public_contact`. The helpers sign that hash into `tag_token`. The controller verifies the token, then checks that each tagged recording is live and inside the mount parent's tree. Tags still do not grant access. Keep the 0.13.0 inbox.

1. Install Messages `0.14.0`. No new migration on top of 0.13.0.
2. Pass `tags:` to `public_contact_form` or `public_contact_modal` when the host already has the recordings.
3. Leave `begin_public_contact(tags:)` as it is for host Ruby that does not use the popup.

Omit `tags:` and the popup matches 0.12.0.

### Upgrading to 0.13.0

Messages `0.13.0` adds a cross-mount inbox of conversations the current actor was added to. Accessible still decides who can open a conversation. The mount message center, `ListGroups`, and `viewable_group_recordings` stay as they are. Keep the 0.11.1 development pins and the 0.11.2 lockfile floors. The Accessible floor stays `~> 0.24`.

1. Install Messages `0.13.0`.
2. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
3. Link to `my_messages_path` from the host. The engine route has no `mount_id`.
4. Call `my_group_recordings(actor:)` when you need that same list in your own screen. Pass `limit:` and `after:` to page it.

The new migration adds `last_message_at` on `recording_studio_message_groups` and backfills it from each conversation's newest kept message. `send_message` keeps the column current.

Inherited view on a workspace or mount still opens the mount message center. It does not put a conversation in this inbox. Only a kept, effective direct grant on the conversation does. Tags are not involved. Unread is a private cursor as of 0.15.0.

```ruby
RecordingStudioMessages.my_group_recordings(actor: current_actor).limit(50)
```

### Upgrading to 0.12.0

Messages `0.12.0` tags a conversation in the same commit that creates it, lists those conversations without an actor, and can pass the same hash into public contact. Accessible still decides who can open a conversation. Keep the 0.11.1 development pins and the 0.11.2 lockfile floors. The Accessible floor stays `~> 0.24`.

1. Install Messages `0.12.0`.
2. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
3. Pass `tags:` to `create_group` and `begin_public_contact` when the recordings are already known.
4. Send counts that have no actor to `tagged_group_recordings`.
5. Add `tags:` or `**` to the public-contact resolver when the message center depends on those recordings. A lambda that only takes `mount_recording:` and `actor:` keeps working.

The new migration adds `tags` `jsonb` on `recording_studio_messages_public_contact_intents`, not null, default `{}`. Leave that column alone. `complete_public_contact` reads it. If a tagged recording or the contact mount is missing or trashed at complete, start a new message.

`tagged_group_recordings` is not an ACL. A conversation with matching tags is included when the caller has no grant. `press_center` and `press_kit` in the samples are examples. A later kit is another key in the same hash.

A failed owner grant now removes the new conversation. In `0.10.0`, `record!` could commit the conversation and a later grant failure could leave it in place.

```ruby
group = RecordingStudioMessages.create_group(
  mount,
  title: "Center message center",
  actor: editor,
  tags: { "press_center" => press_center, "press_kit" => press_kit }
)

RecordingStudioMessages.tagged_group_recordings(
  mount_recording: mount,
  tags: { "press_center" => press_center }
).count
```

### Upgrading to 0.11.1

Messages `0.11.1` checks Accessible `:view` on the mount parent before the engine message center renders, and refreshes development pins. Gemspec floors stay `recording_studio >= 6.1.0` and `flat_pack >= 0.1.331`.

1. Install Messages `0.11.1`.
2. Pin Recording Studio `v6.3.0` and Flatpack `v0.1.341`. Gemfile constraints stay `recording_studio >= 6.1.0` and `flat_pack >= 0.1.331`. Accessible stays `v0.24.1`. Notifications stays `v0.13.1`, Metrics `v0.6.1`, Logs `v0.7.0`, Trashable `v0.11.3`, Cache `v0.5.1` (`~> 0.5`). Users stays `v0.26.3` (0.27.0 renders sign-in in Default Layout). Root Switchable stays `v0.10.0` (0.11.4 drops `layouts/recording_studio_root_switchable/blank`). Admin stays `v2.6.2`. Terms and Conditions has no tag that allows Recording Studio 6.x, so the dummy still loads `test/support/widen_recording_studio_requirement.rb`.
3. There is no Messages migration.
4. Engine `GET /message_groups?mount_id=` 404s without parent view. Conversation `#show` still redirects without a group grant.

### Upgrading to 0.11.0

Messages `0.11.0` pins Flatpack `0.1.331` and uses kit APIs for contact headings, chat TextArea, and modal Turbo cache. Core stays `6.1.0`. Gemspec floors are `recording_studio >= 6.1.0` and `flat_pack >= 0.1.331`.

1. Install Messages `0.11.0`.
2. Pin Flatpack git tag `v0.1.331`. Reload kit CSS and JavaScript. Rebuild host Tailwind.
3. There is no Messages migration.
4. Drop a host `turbo:before-cache` close/unlock on Flatpack Modal. Keep a title unhide if you hid the modal heading. Pass `variant: :chat` on a composer TextArea.

### Upgrading to 0.10.0

Messages `0.10.0` adds message group tags. A conversation can join to host recordings by a host-chosen key. `ListGroups` can require those tags. Accessible still decides who can see the conversation. Core stays `6.1.0`. The Accessible floor stays `~> 0.24`.

1. Install Messages `0.10.0`.
2. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
3. Tag after create, or from a host callback. There is no picker in this gem.

```ruby
RecordingStudioMessages.tag(group, key: "press_center", recording: press_center)
RecordingStudioMessages.tag(group, key: "press_kit", recording: press_kit)

RecordingStudioMessages.viewable_group_recordings(
  actor: current_actor,
  mount_recording: mount,
  tags: { "press_center" => press_center, "press_kit" => press_kit }
)
```

`press_kit` in that hash is optional at the call site. Omit a key to skip that filter. Keys are yours. This gem does not hardcode press names.

### Upgrading to 0.9.3

Messages `0.9.3` lists conversations under one mount with Accessible `recordings_for`. Core stays `6.1.0`. Attachable stays `0.21.1`. Notifications stays `0.13.1`. Users stays `0.26.3`. Metrics stays `0.6.1`. Flatpack stays `0.1.329`. Gemspec floors stay `recording_studio >= 6.1.0` and `flat_pack >= 0.1.315`. The Accessible floor is `~> 0.24`.

1. Install Messages `0.9.3`.
2. Pin Accessible `~> 0.24` and git tag `v0.24.0`. That gem depends on `recording_studio_trashable ~> 0.10` and allows `recording_studio ~> 6.1`.
3. Pass a mount to `viewable_group_recordings`. A blank mount returns an empty list. Hosts that already pass a mount keep the same visible conversations.
4. There is no Messages migration. Accessible `0.24.0` ships the same migrations as `0.21.0`.

## Enablement

Accessible on a root stays `RecordingStudio.enable_capability`. Mixins use `.to`.

```ruby
class Workspace < ApplicationRecord
  recording_studio_recordable label: "Workspace", root: true
  RecordingStudio.enable_capability(:accessible, on: self)
  include RecordingStudio::Capabilities::Messages.to(
    keys: [:support],
    contacts: ->(actor:, mount:, query:) { team_members_for(actor: actor, mount: mount, query: query) }
  )
end

class Mailbox < ApplicationRecord
  recording_studio_recordable label: "Mailbox",
                              root: false,
                              allowed_parent_types: ["Workspace"]

  include RecordingStudio::Capabilities::Messages.to(
    keys: [:inbox],
    access: :inherited,
    public_contact: [:inbox],
    contacts: ->(actor:, mount:, query:) { team_members_for(actor: actor, mount: mount, query: query) }
  )
end
```

Lock membership on a mount key when people must not invite others from the message center
(for example a Support ticket conversation). Default is unlocked.

```ruby
include RecordingStudio::Capabilities::Messages.to(
  keys: [:support],
  membership_locked: [:support]
)
```

`membership_locked: true` locks every key listed in `keys` for that type. When
locked, the panel hides **+ Access** / avatars, and Accessible manage/grant/
update/revoke for conversations under that mount is denied (including direct
manage-access URLs). Conversation view and send auth are unchanged.

Hide Access UI without locking membership when people already inherit access
from the team (for example a press center). `hide_access` uses the same shape
as `membership_locked`. It does not refuse grants and it does not drop
conversations from My messages.

```ruby
include RecordingStudio::Capabilities::Messages.to(
  keys: [:press],
  access: :inherited,
  hide_access: [:press],
  empty_thread: {
    title: "press_centers.messages.empty_title",
    hint: "press_centers.messages.empty_hint"
  }
)
```

`empty_thread:` is optional. Omit it to keep "Nothing here yet. Write the first
line." `title` and `hint` may be i18n keys or strings. Hint is optional.

Pass `recipients:` and `after_send:` on the same `Messages.to` call when a send
should choose who is notified or run host work after the line is saved. The
`recipients:` callable is notify-only. It does not change `create_group` grants.
Messages reads those callables from the mount's parent type, the same way it
reads `contacts:` and `membership_locked:`.

```ruby
include RecordingStudio::Capabilities::Messages.to(
  keys: [:support],
  membership_locked: [:support],
  recipients: ->(message:, actor:, group:, mount:) {
    people_who_should_hear(message: message, actor: actor, group: group, mount: mount)
  },
  after_send: ->(message:, actor:, group:) {
    add_replier_if_needed(message: message, actor: actor, group: group)
  }
)
```

The resolver runs on every send. It receives the saved message, the sender, the
conversation, and the mount. Return `nil` for the default set (everyone with
`:view`). Return `[]` to notify nobody and skip `NotifyGrantedActorsJob`. Return
an array to notify those people, intersected with Accessible `:view`, minus the
sender. An explicit `recipients:` argument on `send_message` wins over the
resolver. `after_send` runs at the end of `write!`, inside the same
`Message.transaction` `SendMessagePersist` already opens, before the notify job
is enqueued. There is no group row lock on send. Use `after_send` to grant the
sender on the conversation in that same commit. A non-callable `recipients:` or
`after_send:` raises `ArgumentError`. Both hooks run for the chat composer
(`MessagesController#create` → `RecordingStudioMessages.send_message`) and for
API / MCP send.

Trusted paths that must still grant under a locked mount wrap the call:

```ruby
RecordingStudioMessages.allow_membership_change do
  RecordingStudioAccessible.grant_access(...)
end
```

`create_group` already uses that for the owner grant. Support `sync_staff_grants`
will use the same helper when Support enables the lock.

### Trusted writes

`RecordingStudioMessages.trusted_write_context` tells a host write policy that
the gem itself is writing a message or a conversation. Outside those writes it
is nil. Inside, it is a frozen value with `action` and `mount_recording`.

| `action` | When it is set |
|---|---|
| `:create_group` | `CreateGroup` is inside `RecordingStudio.record!` for the new conversation |
| `:send_message` | `SendMessagePersist` is inside `RecordingStudio.record!` for the line, again while it stamps `last_message_at` on the conversation, and again while it imports attachments |
| `:rename_group` | `RenameGroup` is inside `root.revise`, after the `:edit` check |

The marker is restored when the block ends, including when the write raises.
A nested write sees its own action, then the outer action comes back. A failed
check in that service (send or rename without `:edit`, or create that never
reaches the write) leaves the context nil. `ensure_mount` does not set it.
Public contact and Support call `create_group` and `send_message`, so those
paths get the same marker. `trusted_write` is for this gem. Hosts read the
context.

This policy allows Message and MessageGroup writes only while the marker is
present, and it rejects rename:

```ruby
RecordingStudio.configure do |config|
  config.authorize_write = lambda do |recordable:, **|
    type = recordable.class.name
    message_types = [
      "RecordingStudioMessages::Message",
      "RecordingStudioMessages::MessageGroup"
    ]
    next true unless message_types.include?(type)

    context = RecordingStudioMessages.trusted_write_context
    next false if context.nil?
    next false if context.action == :rename_group

    true
  end
end
```

Other recordable types still follow the rest of the host policy. Drop the
`:rename_group` line to allow rename as well.

A false result raises `RecordingStudio::AuthorizationError`. `trusted_write`
turns that into `RecordingStudioMessages::NotAuthorized` on that same span.
Create says "You can't start a message here." Send says "You cannot send to
this conversation." Rename says "You cannot open this conversation." Message center send
and create, rename, public contact, and the API keep their existing denial
response.

### Choose an access mode

`Messages.to` takes `access:` and optional `contacts:`. Callers of `create_group` and public contact do not pick a mode. They read those options from the mount's parent type.

Pass `contacts:` when people on that message center should start a conversation and pick who it goes to. Messages calls `contacts.call(actor:, mount:, query:)`. Return the actors that person may message. A blank `query` is the full allowlist. A search string filters it. Without `contacts:`, the New message button does not render and `create_group(..., recipients:)` is rejected.

| Mode | When | `create_group` | Public contact |
|---|---|---|---|
| `:members` (default) | A shared message center whose people are the conversation members | Grants `:admin` to `admin:` when passed, otherwise to the creating actor | Needs an opener. The first resolver recipient who is already an admin on the mount path opens the conversation. Other resolver recipients and the sender get `:edit`. An empty list, or a list with no admin, raises "Nobody can receive this message." |
| `:inherited` | A message center under an owner root (a workspace or similar) | Writes the conversation under the mount and grants nobody. `recipients:` grants `:edit` to the creator and each recipient | No opener. The sender gets a direct `:edit` grant on that conversation only. The resolver is notification-only and may return nothing. That error never appears. |

Team members on an `:inherited` mount see and reply through Accessible inheritance (`:view` reads, `:edit` or stronger creates and replies). `send_message` notifies everyone with effective access of at least `:view`, including people granted only on the mount or root. The sender is left out. Their notification settings decide delivery. Those people still get no direct grant, so a quiet thread does not appear in `/my_messages`. `recipients:` on `create_group` is the exception for grants. It grants `:edit` to the creator and each recipient. `recipients:` on `send_message` names who is notified, intersected with Accessible `:view`. `nil` keeps the default set. `[]` notifies nobody. Explicit **+ Access** grants still do. Tags never grant access. Send and view still go through Accessible. Accessible does not learn about Messages.

Existing direct grants stay as they are. There is no migration. Hosts that already mint staff grants on every new conversation under an owner root should add `access: :inherited` so new conversations stop doing that.

Register every type the dummy or host uses:

```ruby
RecordingStudio.configure do |config|
  config.recordable_types = [
    "Workspace",
    "Mailbox",
    "RecordingStudioMessages::MessageMount",
    "RecordingStudioMessages::MessageGroup",
    "RecordingStudioMessages::Message",
    "RecordingStudioAttachable::Attachment"
  ]
end
```

`MessageGroup` enables Accessible itself. `Message` includes Attachable itself. Do not add Participant recordables.

Mount the screens:

```ruby
mount RecordingStudioMessages::Engine, at: "/recording_studio_messages"
mount RecordingStudioAccessible::Engine, at: "/recording_studio_accessible"
mount RecordingStudioAttachable::Engine, at: "/recording_studio_attachable"
```

## Public API

```ruby
mount = workspace_recording.ensure_message_mount(:support, actor: current_actor)
group = RecordingStudioMessages.create_group(mount, title: "Studio help", actor: current_actor)

RecordingStudioMessages.send_message(
  group_recording: group,
  body: "The quieter crop is in.",
  actor: current_actor,
  files: uploaded_files,
  url: staff_message_center_path
)

RecordingStudioMessages.send_message(
  group_recording: group,
  body: "Only these two.",
  actor: current_actor,
  recipients: [assigned_staff, customer]
)

RecordingStudioAccessible.authorized?(actor: current_actor, recording: group, role: :view)
RecordingStudioMessages.granted_actors(group)
RecordingStudioMessages.tag(group, key: "press_center", recording: press_center)
RecordingStudioMessages.untag(group, key: "press_center")
RecordingStudioMessages.viewable_group_recordings(
  actor: current_actor,
  mount_recording: mount,
  tags: { "press_center" => press_center },
  unread: true
)
RecordingStudioMessages.my_group_recordings(actor: current_actor)
RecordingStudioMessages.my_group_recordings(actor: current_actor, unread: true)
RecordingStudioMessages.unread_count(actor: current_actor)
RecordingStudioMessages.mark_read(group_recording: group, actor: current_actor)
RecordingStudioMessages.unread?(group_recording: group, actor: current_actor)
RecordingStudioMessages.seen_by(group_recording: group, viewer: current_actor)
RecordingStudioMessages.create_group(
  mount,
  title: "Center message center",
  actor: current_actor,
  tags: { "press_center" => press_center, "press_kit" => press_kit }
)
RecordingStudioMessages.tagged_group_recordings(
  mount_recording: mount,
  tags: { "press_center" => press_center }
)
```

`create_group` still takes `title:`, `actor:`, and optional `tags:`. Optional `admin:` sets the `:members` owner instead of the creating actor. On `:inherited` without `recipients:` it writes no grant.

Pass `recipients:` and `body:` to start a conversation with people. The actor needs Accessible `:edit` on the mount. Every recipient must appear in that mount's `contacts:` allowlist. Each recipient gets a direct `:edit` grant. On `:members` the creator stays admin. On `:inherited` the creator gets a direct `:edit` grant only, so the conversation appears in `/my_messages` for the creator and the recipients. The team above an `:inherited` mount still sees it through inheritance. Title may be blank. A blank title is not stored. The name each person sees is computed when it is shown. See Group names. List rows, the panel header, and the page heading truncate with an ellipsis and keep the full name in a title tooltip. A later rename stores the typed title. A blank rename clears it. Body is required. Tags still never grant access.

`viewable_group_recordings(actor:, mount_recording:, tags: nil, unread: false, after: nil, limit: nil)` returns the kept `MessageGroup` recordings the actor can view under that mount. It calls Accessible `recordings_for` with `minimum_role: :view` and `recordable_type` set to `MessageGroup`, then sorts by the latest message time and then by recording id. Pass the mount. A blank actor or a blank mount returns `[]`. Pass `unread: true` to keep conversations whose `last_message_at` is after that actor's `last_read_at`, or that have a `last_message_at` and no read row. That filter joins `recording_studio_message_reads` with the unread predicate after Accessible and tags. `after:` and `limit:` still page that filtered list. The engine index, the staff message center, and the inbox all use this list.

`my_group_recordings(actor:, after: nil, limit: nil, unread: false)` returns a relation of kept conversations that have a kept, effective direct Accessible grant for that actor, across every mount. It does not call `recordings_for`. Inherited access on a root or mount is not enough. The relation orders by `last_message_at` descending, then recording id. Pass `unread: true` to keep conversations whose `last_message_at` is after that actor's `last_read_at`, or that have a `last_message_at` and no read row. `after:` and `limit:` still page that filtered list. A blank actor returns `Recording.none`. Use this for `GET /my_messages`. Keep `viewable_group_recordings` for one mount. An inbox card with `mine: true` uses this same direct-grant list.

`mark_read(group_recording:, actor:)` upserts that person's cursor (`last_read_at` and the latest message id). It requires Accessible `:view`. It also marks that person's unread `:message_received` and `:message_received_personal` notices for that conversation as read, through the Notifications model. It does not grant access. `unread?(group_recording:, actor:)` is true only for a viewer who still has a newer `last_message_at`. `unread_count(actor:)` counts unread rows in `my_group_recordings` with one join. Read rows are private until `read_receipts` is on. `seen_by(group_recording:, viewer:)` then lists current granted readers whose cursor has reached the latest message. Bell clear-all does not change these cursors.

`tag` writes a message group tag row. One group can hold many keys. Each key points at one tagged recording. `untag` deletes that key, or the exact row when you also pass `recording:`. Optional `tags:` on the list is an AND filter over those rows. It does not replace Accessible. Example keys are `press_center` and `press_kit`. This gem does not define a press vocabulary.

`create_group` accepts the same hash. Omit `tags:`, or pass `nil` or `{}`, and the conversation is created with no tag rows. The conversation, the owner grant, and the tag rows commit together. If the owner grant fails, the conversation and the tag rows are gone. A second successful `create_group` with the same tags creates a second conversation. `tag` and `untag` still change tags after the conversation exists.

`tagged_group_recordings(mount_recording:, tags:)` returns an unsorted relation of kept conversations on that mount. Every pair in the hash must match. `nil` and `{}` leave the tag filter off, so the relation is every kept conversation on the mount. The relation does not call Accessible. It is not an ACL. Pass a mount. A blank mount raises `ArgumentError`. A recording that is not a message mount raises `RecordingStudioMessages::Error`. Use this for counts, migrations, and the check before create. Use `viewable_group_recordings` for the message center. Call `.count`, `.exists?`, or `.to_a`. Trashed conversations are left out. Two processes can both read zero and both create. That race stays in the host.

Sending checks Accessible `:edit` on the conversation, writes a Message, stores files through Attachable, stamps `last_message_at`, upserts the sender's read cursor, and notifies the other people in the conversation. On a `:members` mount that is every other direct grant. On an `:inherited` mount that is everyone with effective access of at least `:view`, including access inherited from the mount or root. The sender is left out. Inherited people still get no grant. Pass `recipients:` on `send_message` to name the people who should be notified. That list is intersected with Accessible `:view` on the conversation. `nil` (omitted) uses the mount `recipients:` resolver when one is configured, otherwise the default set. `[]` notifies nobody and does not enqueue the job. After the send commits, `NotifyGrantedActorsJob` runs that fan-out. The request does not wait on notices. A rolled-back send does not enqueue. The job re-checks `:view` before filing. Enqueue failures are logged and do not fail the send. The composer posts to `MessagesController#create`, which calls this same `send_message` path.

When Notifications can accept a reply from someone who can view the conversation and not the workspace (`NotificationAuthorization.visible_for_reply?`), one batched Accessible check splits those recipients. That check runs first. People who can `:view` the workspace root get `:message_received` on that root, including people who can also open `admin_notification_root`. The URL is the one the sender passed, so it should open the workspace panel. Everyone else gets `:message_received_personal`, unless they are filed on `admin_notification_root`. That personal notice has no root, so it shows in their inbox everywhere. Its link is `my_message_path` for that conversation. If that method is missing, people who can `:view` the workspace root still get `:message_received` there. People who cannot, and who can `:view` `admin_notification_root`, get the staff notice on that root. Everyone else still gets `:message_received` on the workspace root. This gem requires Notifications `0.25.0`, which has the method. Title and body come from the registered type. Both audience types use `notices.title` ("New message") and `notices.body`. The `body` param is the sender's first name, a colon, and the line, truncated to 120 characters. A sender with no name keeps the line alone. Params stay `conversation` and `body`.

A reply to either notice is another message. When Notifications provides `register_reply_handler`, Messages registers the same handler for both types. It reads `metadata["message_group_id"]` (a string key), requires the conversation to still be kept, and calls `send_message` as the recipient. `send_message` checks `:edit` again. Files on the reply are `ActiveStorage::Blob` records. A missing or trashed conversation is `rejected(:group_missing)`. A recipient without `:edit` is `rejected(:not_authorized)`. A blank body with no files is `rejected(:empty)`. The reply's own notices use `message_group_path` for that conversation, which does not need a request. Fan-out then points a guest's copy at My Messages. Each notice stores `thread_key` as the conversation id when Notifications accepts it. A workspace notice filed on the conversation root also stores that conversation as `recording` when Notifications accepts `recording:`. The personal notice passes the same conversation. Notifications stores a global notice without a root, and the guest can still reply because they can view the conversation. `:message_received` keeps email available and in-app as the default. A host that registers that type first keeps its channel list. The personal type always offers in-app and email, and includes email in the default only when an email channel is registered. Messages does not read mail.

`:message_received` stays root-scoped. By default a member's copy is filed under the conversation's root, so they see it when that workspace is selected. Staff who should see the same notice in the Admin inbox need a host opt-in:

```ruby
RecordingStudioMessages.configure do |config|
  config.admin_notification_root = -> {
    RecordingStudioMessages::Api::Access.admin_root_recording
  }
end
```

Set `admin_notification_root` to an Admin root `Recording`, or a callable that returns one. Workspace membership is checked first, with one batched `:view` lookup on the conversation root. Anyone who can `:view` that root keeps `:message_received` on it, so a site admin who belongs to the workspace still sees the notice on the workspace bell. Recipients who cannot `:view` the conversation root, and who have Accessible `:view` on the admin recording (the same staff check as operations metrics), get `:message_received_staff` filed there when that root is not the conversation root. Everyone else gets the personal notice. Tickets, mounts, and groups do not move. Leave it `nil` to keep filing on the conversation root. This gem does not add an Admin dependency. Hosts that already resolve an Admin root pass that recording in.

Notifications requires `root_recording` to match the attached `recording` when both are set. Staff copies that file under another root omit `recording` and the line. They keep the URL plus `message_group_id` and `message_id` in metadata. The title is `notices.title`. The body is the conversation name under `notices.staff_body`. That is a separate registered type because the line must not be stored on a notice filed outside the conversation root. `send_message(..., notification_type:)` does not replace it.

```ruby
RecordingStudioMessages.send_message(
  group_recording: group,
  body: "The proof is ready.",
  actor: current_actor,
  notification_type: :host_message
)
```

Register `:host_message` with Notifications before you pass it. `params` must be `[:conversation, :body]`. Messages does not name the caller's product. An unregistered key raises `ArgumentError` and does not write the line.

## Inbox cards

Render one card per source. A person with several kinds of conversation gets several cards. There is no toggle. A source renders nothing until that actor can view a conversation that has a message. The preview query is that check. Placeholder groups and a large message center do not open an empty card.

```ruby
messages_inbox_card(title: "My messages", actor: current_actor, mine: true)
messages_inbox_card(title: "Team inbox", actor: current_actor, mount: mount)
```

`RecordingStudioMessages::InboxCard.new` takes the same keywords. Pass `title:` and either `mine: true` or `mount:`. `limit:` defaults to 3.

`mine: true` reads `my_group_recordings`. That is direct grants. `mount:` reads the same Accessible list as `viewable_group_recordings` for that message center. Both keep a group only when `last_message_at` is set, then take the latest rows. The card is a Flatpack card: a linked title, an unread badge when the count is above zero, and those rows from `messages_inbox_rows` and `InboxPage`. `mine: true` links the title to My messages. `mount:` links it to that mount's conversation index. The title and each row open as a full page (`data-turbo-frame="_top"`). The same rows inside My messages and a message center keep their in-place links. The unread badge uses `unread_count` for `mine: true` and a SQL count of unread viewable groups for a mount. A group with no messages is not a row and is not part of that count.

`mine: true` means direct grants. On a mount using `access: :members`, team members also hold direct grants, so the same thread can appear in both a `mine` card and that mount's card. Hosts that want a clean split use `access: :inherited` on the shared inbox mount.

Messages loads without Recording Studio Dashboard. When that gem is loaded, Messages registers a `:messages_inbox` widget (`empty: :hide`, spans 6 and 12). The widget renders this card. `prepare` returns `Preparation.empty` when the actor cannot view any conversation that has a message, and Dashboard removes the placement. A first row with `empty: :hide` stays first while any card has conversations, and the row drops when every card is empty. Registration runs once per process. Restart the app after Dashboard is added so the widget is registered.

The dashboard context is the actor, or an object that responds to `actor`. Widget `title` is a string, or a Proc that receives the context. Widget `mount` is a message center recording, or a Proc that receives the context.

```ruby
RecordingStudioDashboard.register(:home) do
  row :inboxes, empty: :hide do
    widget :messages_inbox, id: :mine, span: 6, config: { title: "My messages", mine: true }
    widget :messages_inbox, id: :team, span: 6, config: {
      title: ->(context) { context.team_mount.parent_recording.recordable.name },
      mount: ->(context) { context.team_mount }
    }
  end
end
```

Pass that context to `RecordingStudioDashboard.component(:home, context:)`.

## Combined messages card

`:messages_overview` is one card for My Messages and the message centers you list. `:messages_inbox` stays available, including `empty: :hide`. Use the combined card when a dashboard should keep a single messages slot instead of one card per source.

```ruby
messages_overview_card(
  actor: current_actor,
  mine: true,
  mounts: [{ mount: press_center_mount, label: "Press center" }]
)
```

`RecordingStudioMessages::MessagesOverview.new` takes the same keywords. `title:` defaults to "Messages". `mine:` defaults to true. `limit:` defaults to 5. `mounts:` is an array of message center recordings, or hashes `{ mount:, label: }`. `label` is optional. A Proc is allowed for `title:` and `mounts:` when the dashboard calls `prepare`. The Proc receives the dashboard context.

The card lists the latest conversations across those sources in one query, ordered by `last_message_at` descending, then recording id. A conversation the actor can open from My Messages and from a listed center appears once. The unread badge is one SQL count of those same conversations, and it is hidden at zero. Each row shows the source. A listed center uses its `label`, or the message center title from `MessageCenters` (parent name or title, then the registered label). Anything only in My Messages is labeled "My Messages". A center row opens that conversation. A My Messages row opens it in My Messages. The title opens `message_centers_path`. Title and rows set `data-turbo-frame` to `_top`.

With zero conversations the card stays on the page and shows "No messages yet". It does not use `empty: :hide`. `prepare` returns `Preparation.content` even when the list is empty, so Dashboard does not drop the placement.

Only conversations the actor can `:view` are included. `mine: true` uses `my_group_recordings` (direct grants, membership-locked centers excluded). Each mount uses Accessible `recordings_for` with `minimum_role: :view`. A conversation on another root, or one with no grant, is left out.

```ruby
RecordingStudioDashboard.register(:home) do
  row :messages do
    widget :messages_overview, id: :messages, span: 6, config: {
      mine: true,
      mounts: ->(context) { [{ mount: context.press_center_mount, label: "Press center" }] }
    }
  end
end
```

`default_span` is 6. `supported_spans` are 6 and 12. `loading` is `:lazy`, so Dashboard loads the card in the background and shows a shimmer until it is ready. A placement can set `loading: :eager`. Options are `title`, `mine`, `mounts`, and `limit`. Dashboard caches the rendered card with `MessagesOverview.cache_key`. That key follows the actor, those options, the listed mounts, the latest visible `last_message_at`, the actor's latest read time, and grant changes. A blank actor skips the cache. The cached HTML uses inbox names and previews. It does not store ActiveStorage signed URLs.

## Public contact

Public contact is off until a host opts in. Pass `public_contact` to `Messages.to` on the recordable that owns the mount. `true` opts in every key in `keys`. An array opts in those keys. A missing value, `false`, or `[]` leaves the mount off.

```ruby
class Mailbox < ApplicationRecord
  include RecordingStudio::Capabilities::Messages.to(
    keys: [:inbox],
    public_contact: [:inbox]
  )
end
```

The gem page is `recording_studio_messages.public_contact_path(mount_id: mount.id)`. `GET /public_contact` renders the form. A signed-out visitor sees name, email, and message. A signed-in person sees a badge with their name and the message field. The email stays off that screen. Posting a different email does not change who sends. A signed-in post redirects to `public_contact_sent_path`. A signed-out post on the full page redirects to Recording Studio Users' code screen. That sent screen centers the copy, with a hero icon above a larger "Message sent" and "Powered by" the site name. The page loads Flatpack's application stylesheet so primary buttons use the theme colors. The site name comes from Site Settings on that root when the host has it, otherwise the root's name. One primary button leaves the dialog. By default a signed-in sender sees "View conversation" to the new conversation. A verified code signs the sender in, so they see that button too. `public_contact_success_redirect_url` sends that same button to another URL for every sender. In the dialog, the Contact title is hidden on the sent step. The icon defaults to `rocket-launch`. Set `public_contact_sent_icon` to another heroicon name, or to an image path or URL. A value that ends in a common image extension (png, jpg, jpeg, gif, webp, svg, avif, ico), starts with `/`, `http://`, or `https://`, or is any other asset path, renders an `<img>` in that same slot at the heroicon's size. `nil` hides the slot. Refreshing that page does not send again.

`public_contact_form` renders that same form on a host page. A signed-out post still leaves for Users' code screen. A signed-in post still leaves for the sent screen.

`public_contact_mcp_form` renders that same `_form.html.erb` for an MCP Apps / MCP UI widget. Include `RecordingStudioMessages::PublicContactMcpHelper`. It needs no mount and does not look up tokens. The host passes `mcp_form:` and `mcp_record_id_key:`. Messages adds `data-mcp-field` on `id`, `tag_token`, and `body`, posts to `#`, hides the form, and skips the authenticity token. Optional `mcp_form_class:` and `mcp_label_class:` are the host's CSS hooks.

```erb
<%= public_contact_form(mount) %>
<%= public_contact_form(mount, title: "Contact", introduction: "We reply by email.", submit_label: "Send message") %>
<%= public_contact_form(mount, tags: { "press_center" => press_center }) %>
<%= public_contact_form(mount, source: { campaign: "spring" }) %>
<%= public_contact_mcp_form(
      mcp_form: "contact_press_center",
      mcp_record_id_key: "press_center_id",
      mcp_form_class: "presskits-mcp-card-contact",
      mcp_label_class: "presskits-mcp-card-contact-id"
    ) %>
```

`public_contact_modal` keeps the contact steps in a dialog on the host page. The button opens a Flatpack modal. The body is a Turbo Frame whose id is `public_contact_` plus the mount id. That frame has an eager `src` for the same URL the button uses (`presentation=modal`), so the form is already loading when the page renders. The frame loads immediately, including while the dialog is hidden. The button still sets `href` and `data-turbo-frame` to that frame. A click reloads it. The form that is already there stays visible until the new step arrives, so a pending code or an expired note shows up without an empty wait. Compose and "Message sent" replace that frame. The code step draws `RecordingStudioUser::OtpCodeForm` in the same frame. The heading "Verify it's you" sits in the box. On the code step and on "Message sent" the Contact title is hidden, so the box heading is the only one. That box shows the masked email, a code field, Continue, and Resend. It does not show a terms checkbox. Resend and a wrong code stay inside Users' frame. A right code signs the person in. The modal asks that box for an HTML response so Turbo swaps the frame and the Users script can run. The modal copies `csrf_token` from `recording_studio_user:signed_in` onto the finish POST, then posts back into that same frame. The dialog stays open. A signed-in person still skips the code. That same single button leaves the dialog. Closing during the code step does not send another code. Opening the dialog again shows the code box while the pending note is still open, and does not send a second code. After "Message sent", opening it again starts a new note. An expired pending note stays in the dialog with "Send it again".

```erb
<%= public_contact_modal(mount) %>
<%= public_contact_modal(mount, title: "Contact", introduction: "We reply by email.", submit_label: "Send message") %>
<%= public_contact_modal(mount, tags: { "press_center" => press_center }) %>
<%= public_contact_modal(mount, source: { campaign: "spring" }) %>
```

`tags:` is the same hash as `begin_public_contact` and `create_group`. A key is a string. A value is any recording. Messages does not know kits. The helper signs the ids into `tag_token` with Rails `MessageVerifier`, a purpose, and a 24-hour expiry. The modal src carries that token as a query param. The form keeps it in a hidden field. Restart keeps it too. The public contact controller verifies the token before `PublicContact.begin`. A tampered or expired token is rejected. Each tagged recording must be live and inside the subtree of the mount's parent recording. That check walks `parent_recording_id` in batches. It does not use recursive SQL. A rejected token does not create a conversation. The visitor sees "We couldn't send that message. Start a new one." Tags never grant access. Omit `tags:` and nothing in the request changes.

`source:` is an optional flat hash for a new signup. The helper signs it into `source_token` with its own purpose and the same 24-hour expiry, bound to the mount id. The modal URL, the hidden field, and restart keep it. A cached page can still post the token. The controller verifies it before `begin`. A tampered token, an expired token, or a token for another mount is rejected the same way as a bad `tag_token`. Messages does not read the hash. Users checks the keys and values when a new address gets a code. A signed-in person and an existing confirmed account do not send the source. Omit `source:` and the form matches 0.34.0.

Each dialog has its own frame, so two contact dialogs on one page stay separate. A host that still renders a frame with id `public_contact` and links to it keeps working. The response uses the frame id the request asked for. Hosts that render their own frame call `public_contact_modal_frame(mount, introduction:, submit_label:, tag_token:, source_token:)` and point the button at `public_contact_mount_frame_id(mount)`. `public_contact_frame_id` still returns `public_contact`. A normal visit to `public_contact_path`, including `presentation=modal` without the frame header, still uses the centered page. The page posts are full document posts. Coming back to the host page does not restore an open dialog.

Include `RecordingStudioMessages::PublicContactHelper` on the host controller that embeds the web form or modal. Include `RecordingStudioMessages::PublicContactMcpHelper` on the widget host. The defaults are title "Contact", no introduction, and submit label "Send message". Those strings follow I18n (`recording_studio.messages.contact.*`). A submit label counts as that default only when it equals `contact.submit` in the current locale. Passing `title`, `introduction`, or `submit_label` still overrides the locale. The dialog needs Turbo on that page.

Signed-in `begin_public_contact` skips OTP, ignores the submitted email and name, and returns the conversation. The conversation does not store a generated title. A guest's submitted name is still written onto their profile, and that name is what the computed title uses.

Signed-out contact needs Recording Studio Users with email codes. Users is not a dependency of this gem. Mount Users, turn on `otp_enabled`, `otp_login_enabled`, and `otp_registration_enabled`, and register the notification channels those codes use. Pin `recording_studio_user` 0.39.0 or newer only when a new signup should carry `source:` onto `registration.completed`. Older Users is called without `source:` and without `session:`, the same as 0.34.0. New-address public contact sends a code only when OTP registration is on. An existing confirmed account sends a code only when OTP login is on. When registration is off, a new address is refused with "Public contact needs Recording Studio Users email codes." No account is created and nothing crashes.

A signed-out send collects the address here, then Users sends the code. A new email is an OTP registration. Users creates an unconfirmed account when the code is sent and finishes it when the code verifies, and the person is signed in. The code box does not show a terms checkbox. Signup consent belongs on Users `signup_notice_partials` and `after_registration`. This gem does not record that acceptance. An existing unconfirmed OTP account is reused and gets a registration code. An existing confirmed account that can sign in gets a login code, then the person is signed in. An unconfirmed password account is refused with "Confirm that email, then try again." This gem does not confirm that account and does not send a code. This gem does not create a second user for an address that already exists.

Signed-out `begin_public_contact` requires `request:`. Users stores the code on that request's session.

Users does not call this gem back. Messages puts a url-safe signed token on the return path. The purpose is `recording_studio_messages.public_contact_return`. It lasts 15 minutes and names the pending intent. `GET /public_contact/return` shows a finish form and does not send. `POST /public_contact/return` sends when the signed-in person is that intent's address. An expired token, a tampered token, a signed-out visit, or a different signed-in person is refused. A second post returns the same conversation.

The submitted name is stored for an OTP registration whose profile is still blank or still the Users placeholder (the email local-part, "Member", and UTC). "Ada Lovelace" is stored as Ada and Lovelace. "Madonna" is stored as Madonna with no surname. Messages does not invent a time zone, and it does not revise a password account's profile. `registered_with` stays the way the account was created.

```ruby
outcome = RecordingStudioMessages.begin_public_contact(
  mount_recording: mount,
  name: "Ada Lovelace",
  email: "ada@example.com",
  body: "The quieter crop is in.",
  current_actor: current_actor,
  request: request,
  session: session,
  source: { campaign: "spring" }
)

if outcome.awaiting_verification?
  intent = outcome.intent
else
  group = outcome.group_recording
end

group = RecordingStudioMessages.complete_public_contact(intent: intent, actor: verified_user, session: session)
```

`complete_public_contact` is the host call after `verify_otp!` has consumed the code. Pass the same `session:` the code was issued with. On Users 0.39.0 that session makes a new signup emit `registration.completed` with `method: :otp` and, when `source:` was set, that hash. An older Users is called without `session:`. Calling it again returns the same conversation and does not send a second message. The public pages do not call `submit_code!` or `resend!`. Those methods are gone. Resend is the button on the Users code screen.

`begin_public_contact` accepts `tags:`. Signed in, it tags the new conversation and passes the hash to the resolver. Signed out, it stores the tagged recording ids on the pending intent. `complete_public_contact` reads those ids, tags the new conversation, and passes that hash to the resolver. The complete call has no `tags:` argument. Calling it again returns the same conversation.

On `complete_public_contact`, a missing or trashed tagged recording or contact mount is reloaded from the database and raises `RecordingStudioMessages::Error` before the profile is written. The intent stays open. No conversation is written. The visitor message is "We couldn't send that message. Start a new one." The public return does that same check. Users has already confirmed the code by then, so the account can be confirmed even though the message was refused. `create_group` and `tag` do the same live reload. An unsaved recording raises `ArgumentError` with `tagged recording must be saved`. A missing or trashed recording raises `ArgumentError` with `tagged recording is missing`. Old tag rows stay. `tagged_group_recordings` still matches those rows by id.

The engine contact form has no visible tag field. Pass `tags:` to `public_contact_form` or `public_contact_modal` when the popup should carry them. Call `begin_public_contact` from the host when you already have the hash in Ruby.

Set `public_contact_recipient_resolver` to a callable. When the callable lists `tags:` or a keyrest parameter, `begin` and `complete` pass `tags:` as a hash. Keys are strings. Values are recordings. When there are no tags, that hash is `{}`. A callable that only lists `mount_recording:` and `actor:` is called with those two keywords. A value that does not respond to `call` is ignored.

On a `:members` mount the first recipient who is already an admin on the mount path is the actor for `create_group`. Admin on an ancestor counts. Every other recipient gets an `:edit` grant on the new conversation. The sender gets `:edit` too, unless they are that admin. A second grant would replace `:admin`. `create_group` does not notify. `send_message` notifies the other direct grants, which is why those grants exist.

On an `:inherited` mount there is no opener. `create_group` writes no staff grant. The sender gets a direct `:edit` grant. Public contact passes the resolver list as `recipients:`, so those people are notified and are not granted. An empty resolver notifies no one. A later `send_message` on that thread notifies everyone with effective access of at least `:view`, including team members who only inherit from the mount or root. They still get no grant.

There is no file field on this form.

```ruby
RecordingStudioMessages.configure do |config|
  config.public_contact_recipient_resolver = lambda { |mount_recording:, actor:, tags: {}|
    message_center_for(mount_recording, tags)
  }
end
```

A resolver that does not need the hash stays on two keywords.

```ruby
RecordingStudioMessages.configure do |config|
  config.public_contact_recipient_resolver = lambda { |mount_recording:, actor:|
    [User.find_by(email: "admin@admin.com")].compact
  }
  config.public_contact_sent_icon = "rocket-launch"
  config.public_contact_sign_in_after_verification = false
  config.public_contact_success_redirect_url = nil
  config.public_contact_success_redirect_label = nil
  config.public_contact_rate_limit = 5
  config.public_contact_rate_window = 1.hour
  config.public_contact_ip_rate_limit = 3
  config.public_contact_ip_rate_window = 1.hour
end
```

`PublicContact.fulfill!` counts each fulfilled send in `recording_studio_messages_public_contact_sends`. The web form and the API share that count. The default is 5 messages per mount per hour. Completing the same `PublicContactIntent` again does not count a second time. Over the limit, the form and the API both say "You've sent too many messages to this press center. Try again later." The API status is 422.

A guest start is also counted in `recording_studio_messages_public_contact_ip_attempts`, before an account is created and before a code email is sent. The default is 3 starts per `public_contact_ip_rate_window` (1 hour) for one client address, across press centers. Signed-in sends are not counted. The stored value is an HMAC-SHA256 of `request.remote_ip`, keyed with `Rails.application.key_generator`. The raw address is not stored. Over that limit, the in-frame form renders again with "Too many messages from your network. Please try again later." The status is 429. The typed fields stay. The host decides which proxies to trust so `remote_ip` is the visitor. A host behind Cloudflare must set `config.action_dispatch.trusted_proxies`. This gem does not read `X-Forwarded-For` or `CF-Connecting-IP`.

### Contact over the API

The `:press_center` preset places `POST /recording_studio_api/api/v1/<at>/:id/contact` as `<at>_contact`. The path id is the parent recording. The placement key selects its message mount. For the dummy mailbox that key is `inbox`.

`body` is required. `tag_token` is optional and is the same signed token `public_contact_form` writes. The action verifies it with `PublicContact::TagToken` and passes the recordings to `begin_public_contact` as `tags:`. It does not accept a raw tags hash or a recipients list.

An MCP OAuth user token passes the person as `current_actor` (`access_grant.actor`). The action fulfills immediately and does not email a code. A request with no bearer is 401. A client-credentials token with no person, and a grant with no actor, are refused with "Sign in to contact this press center." before `begin_public_contact` runs.

A success returns `conversation` and `message`. Each has `id`, `type`, `root_id`, `parent_id`, and `created_at`. The conversation also has `title`. The message also has `body`.

A caller outside the parent's workspace needs `:view` on their own workspace, and the parent must pass the host's `register_public_target_check`. A parent in the caller's workspace needs `:view` on that parent. That `:view` role does not list other conversations or send into an existing group. Sending into a group still needs Accessible `:edit` on that MessageGroup. A missing, unpublished, or wrong-type parent is 404 `not_found`. A cross-workspace id returns the same body as an id that does not exist. The message is "We couldn't find that item, or you don't have access to it." The rate limit is 422 `invalid_input`.

Messages does not register the published check. Press Centers does. Recipients still come from `public_contact_recipient_resolver`.

### After the message is sent

`public_contact_sign_in_after_verification` (default `false`) is a deprecated no-op. A right code always signs the visitor in, whether the flag is true or false. That covers a new OTP registration and an existing account that verified with a login code. A wrong or expired code never signs anyone in. Someone already signed in is left on that account. Hosts can leave the setting or delete it.

The "Message sent" step, on the full page and in the dialog, shows one primary
button. It leaves the dialog (`turbo_frame: "_top"`).

With `public_contact_success_redirect_url` left `nil`, that button reads
"View conversation" and links to the new conversation. It appears when the
sender is signed in.

Set `public_contact_success_redirect_url` and that same button uses the
configured URL instead, for new and existing users, signed in or not. Give a
String, or a callable that receives `mount_recording:`, `group_recording:` (the
new conversation), `user:` (the sender), and `request:` and returns a URL. A
blank result hides the button.

`public_contact_success_redirect_label` sets that button's text. Leave it `nil`
for the translated "View conversation" (`contact.view_conversation`).

```ruby
RecordingStudioMessages.configure do |config|
  config.public_contact_success_redirect_url = lambda { |mount_recording:, group_recording:, user:, request:|
    Rails.application.routes.url_helpers.inbox_path
  }
  config.public_contact_success_redirect_label = "Go to your inbox"
end
```

On a `:members` mount, if nobody in that list is already an admin on the mount path, `begin` raises `RecordingStudioMessages::Error` with "Nobody can receive this message." and does not send a code. On an `:inherited` mount that check is skipped.

```text
form
└── pending intent, body stored for 24 hours
    └── Users email code
        └── signed-in person matches the pending address
            └── POST /public_contact/return
                └── create_group (`:members` uses the admin recipient; `:inherited` uses the sender)
                    └── `:members` grants opener, sender, and other recipients; `:inherited` grants only the sender `:edit`
                        └── send_message
                            └── intent fulfilled, body cleared
```

The pending row expires 24 hours after `begin`. An expired row does not send. Once the conversation exists, the body is cleared and `message_group_id` is set in the same write as the group, the grants, and the message. A retry of that intent returns the conversation. It cannot send twice. The form does not accept attachments.

Header faces come from one Accessible avatar group (Accessible `0.69.1`) with `scope: :all`, so people who inherit access from the mount or parent still show. When Accessible `recording_studio_accessible_manage_access?` is true and `hide_access` is off, that group is `recording_studio_accessible_avatars` (faces plus manage, or **+ Access** when nobody listed has a face). Otherwise it is `recording_studio_accessible_viewer_avatars`. On a `membership_locked` mount the header omits faces and Accessible refuses membership changes (see Enablement). On a `hide_access` mount the header still shows faces, without a link into Access, and omits **+ Access**. Accessible still allows grants. The picker pane keeps `plain: true` (no host header hooks) and still shows people.

## Overridable helpers

A host helper with the same name replaces the engine helper. Support does this for `messages_inbox_href(group_recording)` so staff message center links stay on the messages mount.

The open conversation panel calls three hooks. Each takes the open conversation, the current actor, and the conversation's parent mount recording. All three return `nil` until a host overrides them. Return html-safe markup. These hooks add no strings of their own. They grant no access. The host must check Accessible before it renders anything that should stay private.

| Helper | When it shows |
|---|---|
| `messages_panel_right_header(group_recording, actor:, mount:)` | Flatpack `Chat::Panel` `right_header`. Alone, the part is `flex` at every width. When the mobile hook also returns content, this part is `hidden sm:flex` (shown at 640px and up). |
| `messages_panel_right_header_mobile(group_recording, actor:, mount:)` | Flatpack `Chat::Panel` `right_header_mobile`. Shown below `sm` (`flex sm:hidden`). |
| `messages_panel_after(group_recording, actor:, mount:)` | Once, after the panel, inside the `messages-message-center-panel` turbo frame. Use a fixed modal. |
| `messages_list_toolbar(mount:, actor:)` | Beside the unread toggle in the conversation list header, after the toggle. `mount` is the message center's `MessageMount` recording, or nil on `/my_messages`. Desktop and stacked (mobile) list headers both render this slot. |
| `messages_list_header_title(mount:, actor:)` | `Chat::Header` `title` on the conversation list. Default is the message center name (`messages_inbox_title`, or `inbox.my_title` when `mount` is nil). Return a string to replace it, or nil to leave the title blank. The title is one truncated line with the full string in a `title` tooltip. `mount` is the message center's `MessageMount` recording, or nil on `/my_messages`. |

A nil or blank panel-hook return omits that piece, and the panel markup stays as it is without the hook. The list toolbar hook is the same. A blank toolbar return leaves only the unread toggle. The list title defaults to the message center name. A nil return leaves `Chat::Header` with no name. The name is one truncated line with the full string in a `title` tooltip. The panel passes a right-header slot only when that hook returns content (`panel.right_header` and `panel.right_header_mobile`). Each filled slot wraps the host markup in `flex items-center gap-2 whitespace-nowrap p-4`, matching Flatpack's documented `Chat::Panel` actions and `Chat::Header`'s `p-4`. Flatpack 0.1.341's right-header parts have no padding of their own. On Flatpack 0.1.341, `right_header` is `hidden sm:flex` only when `right_header_mobile` is also supplied. A lone `right_header` stays `flex` at every width. When both return content, both slots are in the DOM and CSS hides one, so their ids, Stimulus targets, and `aria-controls` targets must differ. Pass only the mobile hook and the compact actions show below `sm`.

The same partial renders on the staff message center, `/my_messages`, and the `/my_messages/:id` Turbo stream that replaces the panel. A host header updates whenever that panel updates. A send that includes `client_token` replaces the pending bubble and leaves the list and composer in place. A send without that token still replaces the message list and composer.

`messages_panel_after` is a sibling after the panel, still inside the `h-full` turbo frame. That frame sits in `Chat::Layout`'s `overflow-hidden` panel column, so in-flow markup is clipped. Flatpack's modal backdrop is `fixed inset-0`, so a modal is not clipped and does not add height in the frame.

Branch on the mount when the host has more than one message center:

```ruby
def messages_panel_right_header(group_recording, actor:, mount:)
  return unless mount&.recordable&.key.to_s == "support"

  render "support/ticket_status", group_recording: group_recording, actor: actor
end

def messages_panel_right_header_mobile(group_recording, actor:, mount:)
  messages_panel_right_header(group_recording, actor: actor, mount: mount)
end

def messages_panel_after(group_recording, actor:, mount:)
  return unless mount&.recordable&.key.to_s == "support"

  render "support/ticket_status_modal", group_recording: group_recording, actor: actor
end
```

Compare `mount` itself when the host has several recordings that share a key, such as one press-center mount per site plus `:support`.

## Screens

The message center opens on `message_groups#index` as Flatpack `Chat::Layout` `:split`. A named `mount_id` must pass Accessible `:view` on the mount parent or the request 404s before the title reads that parent name. The list `Chat::Header` shows the message center name. A host override of `messages_list_header_title` replaces it. A nil override leaves that title blank. `viewable_group_recordings` fills the sidebar with the kept conversations on that mount that the actor can view. `GET /my_messages` is the same message center without a mount. `my_group_recordings` fills that sidebar from kept direct grants across every mount. Each row names the mount parent. Opening a conversation keeps `/my_messages` in the sidebar and in the back link. A conversation older than the first page is still the first sidebar row on `/my_messages/:id`, and that row is the current page. Accessible `recordings_for` supplies those rows (`minimum_role: :view`), and the helper sorts them by latest message time, then recording id. A request with no mount shows an empty sidebar. There is no Participant list, Pundit, CanCan, or host `admin?` check. Sidebar rows are `Chat::InboxRow` only (name + latest line). The panel slot is the existing `Chat::Panel` in a `messages-message-center-panel` turbo frame. Clicking a row keeps the split message center mounted: InboxRow sets `turbo_frame`, and Layout Stimulus `openPanel` / `showPanel` shows the panel under the split breakpoint (`sm` by default). Do not full-visit show from a row. Hollow empty-grant groups stay off the sidebar. Product pages use Recording Studio's default layout. `RecordingStudioMessages.configuration.layout` defaults to `nil`, which follows `RecordingStudio.configuration.layout` and then `recording_studio/default_layout`. Set a string layout name, `false` for no layout, or a keyword callable `->(controller:) { ... }` that returns a String, `nil`, or `false`. The layout sets `data-theme="rounded"` on `<html>`. Do not fork Chat::Panel CSS. Do not fork Chat::Layout split CSS. Flatpack `>= 0.1.347` supplies a fluid split from `sm`, rounded theme tokens for charcoal Send buttons, outgoing bubbles on the neutral surface, `InlineEdit` for the conversation name when the actor has Accessible `:edit`, and bubble times that stay in the DOM until hover, tap, or focus. Messages inserts `Chat::DateDivider` for a new day and for a gap longer than `time_break_after` (15 minutes by default). The last group's `status` slot is `Chat::SentAt` until `read_receipts` shows seen faces. A rename updates `messages-inbox-title-<id>` on that list row and leaves the v0.17 right-header hooks and padding alone. The message center picker still uses `content_for :title` (and `:subtitle`). A mount inbox and My messages do not, so no page heading sits above the chat card. `messages_center_document_title` sets the browser tab. Back and close use `flat_pack_page_nav`. The message center picker back control uses history. The host root is the fallback (`page_nav.back`, "Back"). The close X appears only when the page is opened with `return_to`. My Messages and a mount inbox back to the picker, and the tooltip is the picker title. A conversation backs to its list (`/my_messages` or that mount's index), including when the My Messages panel is plain. Extra actions use `register_page_nav` or `content_for :page_nav_right`. Chat::Header has no back. On stacked widths, Chat::Layout's Back to conversations returns to the list; do not hide it. Do not put Sign out or Root Switchable in the page slot.

The message center fills the viewport under the host's page nav. There is no page heading above the card. `Chat::Layout` is `h-full`, so height lives on the wrapper (`h-[calc(100dvh-11rem)]`, matching the top nav and layout padding). The same wrapper is `w-full min-w-0` so the split can shrink inside core `main`. Messages scroll inside the panel and the composer stays on the bottom edge instead of sitting under the browser chrome. A host with different chrome passes `message_center_height_class` to the partial. Do not set the height on `Chat::Layout` itself; its own `h-full` wins.

Composer uploads go through Attachable. Send replaces the thread in place over Turbo (the message list and composer). There is no Action Cable in this version. Look at the live kit: [Chat::Layout](https://flatpack.bowerbird.io/demo/chat/layout), [Chat::InboxRow](https://flatpack.bowerbird.io/demo/chat/inbox_row), [Chat::Panel](https://flatpack.bowerbird.io/demo/chat/panel), and [Chat demo](https://flatpack.bowerbird.io/demo/chat/demo).

## Operations metrics

The engine registers four site-wide metrics on `:operations` (`blast_radius: :site`). `api_authorize` uses `RecordingStudioMessages::Api::Access.can_view?`. This gem does not call `RecordingStudioMetrics::Api.register!`. The host registers Metrics endpoints once:

```ruby
RecordingStudioMetrics::Api.register!(api: :operations)
```

RecordingStudio MCP `0.17.0` adds one read-only tool per exposed metric. The tool name is the identifier with its single dot replaced by a hyphen. `from`, `to`, and `interval` apply to timeseries only.

| Identifier | MCP tool | Window |
|---|---|---|
| `messages.sent_over_time` | `messages-sent_over_time` | `from`, `to`, `interval` |
| `message_groups.created_over_time` | `message_groups-created_over_time` | `from`, `to`, `interval` |
| `contact_intents.submitted_over_time` | `contact_intents-submitted_over_time` | `from`, `to`, `interval` |
| `contact_intents.converted` | `contact_intents-converted` | none |

See [How Recording Studio Messages works](docs/how-it-works.md#operations-metrics).

## Dummy host

`test/dummy/` is a host that proves the gem. It is not the product.

Dummy credentials (`test/dummy/config/credentials.yml.enc`) are encrypted with the shared RecordingStudio_* development master key. Set `RAILS_MASTER_KEY` or put that key in `test/dummy/config/master.key` (gitignored). Keep the encrypted file; do not generate a per-repo dummy key.

Authenticated dummy pages use Recording Studio's default layout (`recording_studio/default_layout`) so back/close chrome and Flatpack alerts come from core. The dummy controller calls `recording_studio_layout` and returns `"application"` only for Devise. Messages screens follow `RecordingStudioMessages.configuration.layout` (`nil` by default). Do not put Sign out or Root Switchable in that slot. The Users gem owns `/users/sign_in` and renders its auth layout (`layouts/recording_studio_user/auth`), with Flatpack CSS/JS plus Turbo.

| Field    | Value              |
|----------|--------------------|
| Email    | admin@admin.com    |
| Password | Password           |
| Email    | casey@example.com  |
| Password | Password           |

The dummy switches English and French with Recording Studio Internationalization by `PATCH /recording_studio_internationalization/locale`. The top nav does not include a language selector. Conversation titles and seeded message bodies stay in the language they were written.

The dummy proves two mounts at once:

- `support` on Studio Workspace → Staff message center (`/staff/message_center`) lands on the conversation list
- `inbox` on the Site mailbox → Inbox (`/inbox`) lands on the conversation list (one row)

The dummy mounts Recording Studio API at `/recording_studio_api`. Its initializer sets `config.root_type` to `"Workspace"` and does not set `api_management_authorization_required`. Hosts need `recording_studio_api` >= `1.31.0`, must set `config.root_type` (required since API 1.26), and must remove `api_management_authorization_required`.
Home also has a Contact button to that inbox's public form, and an Admin button. Admin is on `v2.20.0` and mounts Site Settings (`v0.6.0`) and Terms and Conditions (`v0.22.0`). Publishable is on `v1.5.0` and serves public `/terms/:uuid/:slug` and `/privacy/:uuid/:slug`. Root Switchable is on `v0.17.0` and uses the Recording Studio default layout. The switch page needs Accessible `:view` on the current root. Users is on `v0.47.0` so public contact can use its code screen. `config.mail_from` is `messages@example.com`. Cache is `v0.8.0`. Recording Studio is on `v7.8.0`. The dummy sets `config.authorize_write` so a present actor may write, including a new root. Accessible is on `v0.69.1`. The dummy `admin_root_resolver` returns the Studio Workspace root so Accessible's page authorizer can allow an admin grant there. Attachable is on `v0.34.0` and needs Moveable `v6.1.0`. Recording Studio API is on `v1.31.0`. The dummy registers `RecordingStudioApi::AdminApi` only when `admin_root_recordable_type_names` is present, which is what core 7.3 requires before that class declares. Notifications through `0.19` and Users through `0.31` still register `:id` endpoints without a recordable type, so the dummy opts those callers out and leaves the Messages endpoints scoped. Notifications is on `v0.25.0`. Metrics is on `v0.10.0`. Logs is on `v0.9.0` because Admin loads it. Icons is on `v0.5.0`. Trashable is on `v1.3.0` and registers the kept filter. The dummy schema has `purge_at` and `recording_studio_events.root_recording_id`. Kept queries use `Recording.kept` and `RecordingStudio.kept_sql`. Internationalization is on `v0.3.0` and is dummy-only. Flatpack is on `v0.2.32`. `view_component` is `4.19.0`. The messages gemspec requires `recording_studio >= 7.0, < 8.0`, `flat_pack >= 0.1.349`, `recording_studio_accessible >= 0.69.1, < 1.0`, `recording_studio_api >= 1.31.0, < 2.0`, `recording_studio_attachable >= 0.28.0, < 1.0`, `recording_studio_metrics >= 0.9.0, < 1.0`, and `recording_studio_notifications >= 0.25.0, < 1`. Terms registers `Section` and `Clause`, and Terms documents live under the shared `Library` root. Seeds create roots with `create_root_recording!`. The table is the dummy lock. The root Gemfile pins the same family tags.

Seeds add **Studio help** and **Launch notes** on support, **Site inbox** on the mailbox, Ada Staff, Casey Patron, the Relay agent, lines in each message center, and a hero-still attachment on the inbox. An empty conversation stays on the support mount so `+ Access` can be shown when opened by URL.

| Gem | Constraint | Tag | Locked `VERSION` |
|---|---|---|---|
| `recording_studio` | `~> 7.8` | `v7.8.0` | `7.8.0` |
| `recording_studio_accessible` | `~> 0.69` | `v0.69.1` | `0.69.1` |
| `recording_studio_attachable` | `~> 0.34` | `v0.34.0` | `0.34.0` |
| `recording_studio_notifications` | `~> 0.25` | `v0.25.0` | `0.25.0` |
| `recording_studio_metrics` | `~> 0.10` | `v0.10.0` | `0.10.0` |
| `flat_pack` (repo `bowerbird-app/flatpack`) | `~> 0.2` | `v0.2.32` | `0.2.32` |
| `view_component` | `4.19.0` | | `4.19.0` |
| `recording_studio_user` (dummy host only) | `>= 0.39.0` | `v0.47.0` | `0.47.0` |
| `recording_studio_cache` (host pin for Users / Root Switchable) | `~> 0.8` | `v0.8.0` | `0.8.0` |
| `recording_studio_admin` (dummy host only) | `~> 2.20` | `v2.20.0` | `2.20.0` |
| `recording_studio_logs` (Admin loads it) | `~> 0.9` | `v0.9.0` | `0.9.0` |
| `recording_studio_api` (the gemspec, Attachable, and the dummy) | `~> 1.31` | `v1.31.0` | `1.31.0` |

There is no `recording_studio_flatpack` gem. The UI kit is `flat_pack` from [github.com/bowerbird-app/flatpack](https://github.com/bowerbird-app/flatpack). Use the live kit at [https://flatpack.bowerbird.io/](https://flatpack.bowerbird.io/).

## Internationalization

The gem ships **English only** in `config/locales/en.yml`. Keys nest under `recording_studio.messages.*`:

```ruby
t("recording_studio.messages.contact.submit")
t("recording_studio.messages.composer.placeholder")
t("recording_studio.messages.flashes.sent")
t("recording_studio.messages.notices.title")
t("recording_studio.messages.notices.body", body: text)
```

Hosts own other languages. Copy `recording_studio.messages.*` into `config/locales/<locale>.yml` and list that locale in `config.i18n.available_locales`. Do not add `RecordingStudio_Internationalization` as a dependency of this gem — it is optional on the host (the dummy uses it to switch English/French).

`inbox_card.unread`, `panel.seen_by`, and `errors.unknown_recipient` have `one` and `other`. Seen-by and unknown recipients join names with `to_sentence`, which reads `support.array` connectors for the current locale. Rails supplies the English connectors. A host locale supplies its own. Notification preference labels (`notifications.message_received`, `notifications.message_received_personal`, and `notifications.message_received_staff`) and the notice title (`notices.title`) use the same files. Each type also has a `trigger` sentence.

`config.message_center_*` strings are locale-insensitive. A value set there replaces the YAML for every language. Leave those settings unset and translate `recording_studio.messages.message_centers.*` in YAML.

Conversation titles, message bodies, and attachment names written to the database are data and stay in the language they were stored. Notice rows store translation keys and `params`. The inbox renders them in the viewer's locale. `notices.body` is `"%{body}"`, so the preview text is the same in every locale. That stored preview already includes the sender's first name when one is known. OTP mail is owned by Recording Studio Users. The contact code screen is Recording Studio Users copy, not keys in this gem.

## Out of this version

Realtime, typing, and Support-specific copy. Email is an available channel on `:message_received`. Hosts opt in. The default stays in-app. The personal type includes email in its default only when an email channel is already registered. The dummy host mounts Admin for Site Settings and Terms. Messages itself does not ship an admin screen.

## Documentation

Engine internals stay in `docs/gem_template/` as architectural reference. The README and dummy app are the source of truth for this gem.

## Cloud Agent boot

Cloud Agent Builds run `.cursor/install.sh`, then `.cursor/fetch-skills.sh`.
The install hook provisions a cold image. On a warm snapshot it skips apt,
ruby-build, db:prepare, and tailwind when Ruby, bundle, and Postgres are
already usable. If `RAILS_MASTER_KEY` is set, it writes gitignored
`test/dummy/config/master.key` so dummy credentials decrypt. Fetch-skills
always runs last. `.cursor/start.sh` starts
PostgreSQL on each boot. Rebuild with Draft off to load a new pack. See
[Cursor skills in Cloud Agents](docs/cursor-skills.md).
