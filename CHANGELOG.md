# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0/).

## [Unreleased]

## [0.60.0] - 2026-12-23

Message centers can declare their own notification preference type.

### Added

- `notification_type:` on `RecordingStudioMessages.register_message_center`. People who can view the conversation root get that type, unless `send_message` or `create_group` pass their own `notification_type:`. People who cannot view that root still get `:message_received_personal`. Register the custom type with Notifications under `category: :messages` and `params: %i[conversation body]`. Messages registers the inbound reply handler for that type. Hosts may register the message center and the notification type in either order.

### Upgrade notes

Bump to **0.60.0**. Hosts that want a center-specific preference type pass `notification_type:` on `register_message_center` and register that type with Notifications. Existing sends keep `:message_received` and `:message_received_personal` when the center omits the option. There is no Messages migration. No new ENV.

## [0.59.0] - 2026-12-22

Message notices now group under Messages. Staff filing on an Admin root is gone.

### Changed

- `:message_received` and `:message_received_personal` register with `category: :messages`. Notifications looks up `categories.messages` and falls back to the titleized symbol, so the preferences group reads Messages.

### Removed

- `:message_received_staff` is no longer registered. Recipients who cannot `:view` the conversation root get `:message_received_personal`, or `:message_received` on that root when personal notices are unavailable.
- `config.admin_notification_root` and `resolved_admin_notification_root` are gone. Fan-out no longer files a copy on an Admin root.

### Upgrade notes

Bump to **0.59.0**. This is a breaking change. Remove any host assignment of `config.admin_notification_root`. Stop registering or listening for `:message_received_staff`. Drop `notices.staff_body` and `notifications.message_received_staff` from host locales. There is no Messages migration. No new ENV.

## [0.58.9] - 2026-12-22

Inbox rows, the combined messages card, and the message-center list do less repeated work.

### Changed

- `MessagesOverview.cache_key` versions the Dashboard fragment from the actor, widget options, listed mounts, the latest visible `last_message_at`, every read cursor for that actor, grants on the mount ancestor chain, dependent-grant manager recordings, and the names the card shows. A blank actor still skips the fragment. Cached HTML does not store ActiveStorage signed URLs.
- `InboxPage` batch-loads grants, first senders, parents, and mount owners, then computes each conversation title once. Inbox rows, the overview card, and the message-center list reuse that page.
- `message_center_rows` is memoized per request for one actor and root. Mount visibility uses Accessible `roles_for`. Unread badges use a grouped SQL count. `unread_count(actor:, mount_recording:)` counts in SQL instead of loading unread groups. `ListGroups` applies the unread filter with the same unread predicate.

### Upgrade notes

Bump to **0.58.9**. Hosts that render Dashboard `:messages_overview` pick up fragment caching from the new `cache_key`. Hosts that call `message_center_rows` more than once in one request reuse the first list. There is no Messages migration. No new ENV.

## [0.58.8] - 2026-12-22

Message center loading rows keep a gap between the title and subtitle shimmers.

### Changed

- Message center loading rows keep a gap between the title shimmer and the shorter subtitle shimmer. Both bars sit in a Flatpack stack (`gap: :sm`). The 24px icon block and the row divider stay as they are.

### Upgrade notes

Bump to **0.58.8**. The picker loading rows show a gap between the two shimmer bars. Hosts that override `message_centers/loading` should keep that gap. There is no Messages migration. No new ENV.

## [0.58.7] - 2026-12-21

My Messages MCP display titles no longer collide with Press Center.

### Changed

- `preset: :my_messages` titles `send_my_message` **Reply in my messages** and `count_unread_my_messages` **Count unread my messages**. Tool names, routes, descriptions, and schemas stay the same. Press Center still titles send **Reply to message** and unread count **Count unread conversations**.

### Upgrade notes

Bump to **0.58.7**. MCP and OpenAPI clients that keyed off the old display titles should use the new strings. Hosts that pass `titles:` for those actions keep their overrides. There is no Messages migration. No new ENV.

## [0.58.6] - 2026-12-21

Hosts can render the Messages picker modal without the trigger button.

### Added

- `message_center_picker_modal(title: nil, root: nil)` draws the same Flatpack modal as `message_center_picker`, without the Messages button. `title:` sets the modal heading; a blank value uses `RecordingStudioMessages.message_center_title`. `root:` puts `root_id` on the Turbo Frame URL. The modal still renders at most once per request, including when `message_center_picker` or `messages_register_center_page_nav` also run on that page.

### Changed

- `message_center_picker` and `messages_register_center_page_nav` call `message_center_picker_modal`. The private `messages_picker_modal_markup` helper is gone.

### Upgrade notes

Bump to **0.58.6**. Call `message_center_picker_modal` when the page already has its own Messages way-in and only needs the modal. `message_center_picker` still renders the button and the modal. Replace any host call of `messages_picker_modal_markup` with `message_center_picker_modal`. There is no Messages migration. No new ENV.

## [0.58.5] - 2026-12-20

The Messages picker modal shows two shimmer rows while the list loads.

### Changed

- The picker modal keeps the Messages title and close control, and loads the center list in `turbo-frame#messages-message-centers-picker`. Until that frame arrives, the modal body is the same bordered card with two placeholder rows: a 24px icon block, a title bar, and a shorter subtitle bar, with a divider between the rows. There is no unread-badge placeholder. The placeholders use `FlatPack::Skeleton::Component`. One `role="status"` names the wait as Loading messages. The full-page `/message_centers` list still renders on the first response. The conversation panel spinner is unchanged.
- `message_center_picker(root:)` puts `root_id` on that frame URL, so the loaded modal follows the current root. A host that renders `message_centers/modal` with `rows:` still draws that list immediately.

### Upgrade notes

Bump to **0.58.5**. Opening Messages shows two shimmer rows, then the same list. A plain GET of `/message_centers` is unchanged. Translate `recording_studio.messages.message_centers.loading` if you ship extra locales. Hosts that override the picker modal and load it through their own Turbo Frame should use the same two-row placeholder, or keep rendering `rows:`. There is no Messages migration. No new ENV.

## [0.58.4] - 2026-12-18

New message notices lead with the sender's first name.

### Changed

- `:message_received` and `:message_received_personal` store `body` as the sender's first name, a colon, and the line (`Marco: Sending a reply after deploy`), still truncated to 120 characters. `ActorName.first_name` uses the profile first name, or the actor's own first name, whole. When that is blank, it uses the first word of `full_name`, `name`, or a custom display name, then a last name. A sender with none of those keeps the line alone. The email prefix is not used. Params stay `conversation` and `body`. `:message_received_staff` still omits the line.

### Upgrade notes

Bump to **0.58.4**. Existing notice rows keep the body they already stored, and `notices.body` stays `"%{body}"`. Host types that declare `conversation` and `body` now receive the prefixed line in `body`. `ActorName.for` is unchanged, so bubbles and conversation titles still use the full display name. There is no Messages migration. No new ENV. No host call change.

## [0.58.3] - 2026-12-18

Switching conversations highlights the clicked row immediately, and an open thread loads attachments once.

### Changed

- The split-view wrapper uses `recording-studio-messages--conversation-switch`. A plain left click on a sidebar row that targets `#messages-message-center-panel` moves the active row and shows the panel spinner before the thread response arrives. Modified clicks, a new tab, and downloads leave the row alone. A Turbo Stream click still tracks the visit after Turbo has already called `preventDefault`. The spinner sits beside the frame, so a My Messages stream does not remove it. A stream older than the latest click is not rendered, even after that click has already landed. Loading clears when that visit lands, on a matching fetch or frame error, and before Turbo caches the page.
- The message list loads kept attachment recordings for the open lines in one query and passes that map into each line. A single-line render still uses `message_attachments_for`.
- `mark_read` accepts `authorized: true` when the caller already checked `:view`. HTML show actions pass it. A cursor already on the latest line skips the read-row write and the notice update.

### Upgrade notes

Bump to **0.58.3**. Hosts that override `_message_list` or `_message` should pass `attachments:` from `message_attachments_by_parent` when they render a whole thread. Omitting `attachments:` still loads that one line. `mark_read` still checks `:view` unless `authorized: true`. Opening a conversation that is already read no longer rewrites the read row or clears notices again. There is no Messages migration. No new ENV.

## [0.58.2] - 2026-12-18

The message center title sits in the conversation list header. The page heading above the card is gone.

### Changed

- `messages_list_header_title` defaults to the message center name: `messages_inbox_title` on a mount, and `inbox.my_title` ("My messages") when `mount` is nil. A host string still replaces it. A nil return leaves the title blank. The title is one truncated line, and the full string is a `title` tooltip.
- Message center screens no longer set `content_for :title`, so the layout does not draw a page heading above the card. `messages_center_document_title` sets the browser tab with `json_escape` and a CSP nonce, so a conversation title cannot close the script tag.
- The message center wrapper default is `h-[calc(100dvh-11rem)]` so the card still fills the viewport without that heading. Hosts that pass `message_center_height_class` keep their own value.
- The dummy app no longer renders a second New button from `messages_list_toolbar`. The round New message control stays. The dummy titles the support and inbox list headers "Staff message center" and "Inbox".

### Upgrade notes

Bump to **0.58.2**. The list header shows the message center name, and the heading above the chat card is gone. A host that already returns a string from `messages_list_header_title` is unchanged. Return nil from that hook to keep the title blank. `messages_list_toolbar` is unchanged. Hosts that sized the card with the old `15.5rem` offset can pass `message_center_height_class` if their own chrome still needs it. There is no Messages migration. No new ENV.

## [0.58.1] - 2026-12-17

The message centers list sits in a bordered Flatpack card. Rows have a horizontal line between them. An unread count uses the danger badge.

### Changed

- `message_centers/_list` renders `FlatPack::Card::Component` with `border: :default` and `padding: :md` around the list. `FlatPack::List::Component` sets `divider: true`. The full-page index and the picker modal both use that partial. `frame_id` still switches a row to the split href.
- The unread count on a message centers row uses `FlatPack::Badge::Component` `style: :danger` and `size: :sm`.

### Upgrade notes

Bump to **0.58.1**. The message centers page and the picker modal draw a bordered card around the list, with padding between the border and the rows, and a line between rows. Unread counts on those rows use the danger badge. There is no Messages migration. No new ENV. No host call change.

## [0.58.0] - 2026-12-17

One Messages card lists My Messages and the message centers a host chooses.

### Added

- `:messages_overview` and `messages_overview_card`. `default_span` is 6. `supported_spans` are 6 and 12. `loading` is `:lazy`, so the card loads in the background with a shimmer. A placement can set `loading: :eager`. Options are `title` (default "Messages"), `mine` (default true), `mounts` (recordings, `{ mount:, label: }` specs, or a Proc), and `limit` (default 5). The card stays visible when there are no conversations and shows "No messages yet". The title opens Messages. Each row names its source and opens that conversation.

### Changed

- `:messages_inbox` still hides when its one source has no conversation with a message. The preview query is that check. A mount card counts unread with SQL.

### Upgrade notes

Bump to **0.58.0**. Existing `:messages_inbox` calls stay valid, including `mine: true`, `mount:`, and `empty: :hide`. To replace two inbox widgets with one card, register `:messages_overview` and remove those placements.

```ruby
widget :messages_overview, id: :messages, span: 6, config: {
  mine: true,
  mounts: ->(context) { [{ mount: context.press_center_mount, label: "Press center" }] }
}
```

A conversation the person can open from My Messages and from a listed center appears once, and the unread badge counts it once. The widget loads lazily. A placement can set `loading: :eager` to draw it with the page. There is no Messages migration. No new ENV.

## [0.57.3] - 2026-12-17

Message notice types list `:push` as an opt-in channel in Notification preferences.

### Changed

- `:message_received`, `:message_received_personal`, and `:message_received_staff` include `:push` in `available_channels`. `default_channels` are unchanged.

### Upgrade notes

Bump to **0.57.3**. People can turn on Push for those message types in Notification preferences. Existing defaults stay as they are. There is no Messages migration. No new ENV. No host call change.

## [0.57.2] - 2026-12-17

Top-nav message center buttons render at medium size.

### Changed

- The page-nav message center dropdown and the centers picker button use Flatpack's medium size.

### Upgrade notes

Bump to **0.57.2**. Top-nav message center buttons now render at medium size. No host changes are needed. There is no Messages migration. No new ENV. No host call change.

## [0.57.1] - 2026-12-17

A person who can view the conversation root keeps the workspace notice when admin notification filing is on.

### Fixed

- A person who can `:view` the conversation root keeps `:message_received` on that root when `admin_notification_root` is set, even if they can also `:view` the admin root. `:message_received_staff` is only for recipients who cannot view the conversation root.

### Upgrade notes

Bump to **0.57.1**. Hosts that set `admin_notification_root` get `:message_received_staff` on that root only when the recipient does not have `:view` on the conversation root. Workspace members and workspace admins keep the workspace bell, including a site admin who belongs to that workspace. There is no Messages migration. No new ENV. No host call change.

## [0.57.0] - 2026-12-16

Message, conversation, and message center show responses declare typed output fields for Recording Studio API 1.31.0.

### Changed

- `Message` show output is `body`, a nullable string. `MessageGroup` show output is `title`, a nullable string. `MessageMount` show output is `key`, a string.
- The gem depends on `recording_studio_api` `>= 1.31.0`, `< 2.0`. Development and the dummy pin tag `v1.31.0`.

### Upgrade notes

Bump to **0.57.0**. Hosts need `recording_studio_api` >= 1.31.0. There is no Messages migration. No host call change. No new ENV. Show responses still return the same fields.

## [0.56.15] - 2026-12-16

The full-page message centers index no longer wraps the Grid in a Turbo Frame. A row click is a full-page visit.

### Changed

- `GET /message_centers` keeps `FlatPack::Grid::Component.new(cols: 2)` and drops `turbo_frame_tag MessageCenterHelper::FRAME_ID`. Row links stay `row.href` with no `data-turbo-frame` or `data-turbo-action`: My Messages is `my_messages_path`, and each center is that center's messages page, as in `0.56.9`.

### Upgrade notes

Bump to **0.56.15**. There is no Messages migration. No host call change. No new ENV. Hosts that opened a center from this page inside `turbo-frame#messages-message-centers` now get a normal visit (My Messages or the mount inbox). The picker modal is unchanged.

## [0.56.14] - 2026-12-16

The full-page message centers index is a plain two-column Flatpack Grid. Column 2 is blank. A row click is a plain link into that center.

### Changed

- `GET /message_centers` uses `FlatPack::Grid::Component.new(cols: 2)` instead of `Chat::Layout` `:split`. The centers `List` is the first grid item. The second item is empty. That page no longer draws Chat::Layout's border, radius, or background.

### Upgrade notes

Bump to **0.56.14**. There is no Messages migration. No host call change. No new ENV. Hosts that restyled the Chat::Layout split on this page should restyle Grid. Row links and the picker modal are unchanged.

## [0.56.13] - 2026-12-16

The full-page message centers index is still two columns. Column 2 is blank. A row click is a plain link into that center.

### Changed

- `GET /message_centers` keeps Flatpack `Chat::Layout` `:split` from `md` with a `340px` sidebar. The second column is empty. There is no Empty State card and no selected pane.
- Center rows on that page use `row.href` with no `data-turbo-frame`. That is the same full-page open as Messages `0.56.9` (My Messages or the mount inbox).
- `?center=` does not load a pane into column 2. Page-nav dropdown links still use `message_centers_path(center:)`. The Messages way-in still opens the picker modal.

### Upgrade notes

Bump to **0.56.13**. There is no Messages migration. No host call change. No new ENV. Hosts that opened a center by linking `GET /message_centers?center=` now land on the two-column list with a blank second column. Tap a row (or open My Messages / the mount inbox URL) to see threads. The `recording_studio.messages.message_centers.pick_title` locale key is gone.

## [0.56.12] - 2026-12-16

Centers in the page nav are one Flatpack dropdown. A plain GET of the message centers page keeps the two-column layout with no thread list. Thread headers still show one Accessible face group.

### Changed

- Other message centers in the default-layout page nav are one `FlatPack::Button::Dropdown`, not a row of pills. The trigger uses the current center name (or Messages). The Messages way-in stays in that menu with `data-modal-id="recording-studio-messages-message-centers"`. The same dropdown is on the message centers index and on a thread show.
- `GET /message_centers` with no `center` query keeps `Chat::Layout` `:split` and the `340px` centers list. The pane is one centered Flatpack Empty State (`message_centers.pick_title`, "Pick a message center"). There is no thread list and no open conversation until `?center=` names a row. A forged `center` still falls back to My Messages.
- The thread header evaluates the title and `messages_thread_face_group` before `Chat::Header` renders, so the people slot is not lost when the title is an InlineEdit.

### Upgrade notes

Bump to **0.56.12**. There is no Messages migration. No host call change. No new ENV. Hosts that linked a plain GET of `/message_centers` as an open inbox now land on the centers list plus the pick empty state. Pass `?center=` (or tap a row) to open a center. Hosts that registered a Messages picker item still keep it. Translate `recording_studio.messages.message_centers.pick_title` if you ship extra locales.

## [0.56.11] - 2026-12-16

The full-screen message centers page is a two-column desktop layout. The centers column is Flatpack `Chat::Layout` with a `340px` sidebar. A plain GET stays that page. `message_center_picker` still opens the modal picker. Other centers sit in the default-layout page-nav dropdown. Thread faces are one Accessible group.

### Changed

- `GET /message_centers` keeps the existing header. The centers column is the v0.56.9 Flatpack `List` (icon, title, hint, unread badge) in `Chat::Layout` `:split` from `md` with `sidebar_width: "340px"`. Only the selected center's threads and pane sit in the nested `Chat::Layout`. My Messages is selected until `?center=` names another row. Switching centers uses a Turbo Frame and `turbo_action: advance`. A forged or unknown `center` falls back to My Messages. Below `md` the layout stacks list then pane.
- My Messages and a mount inbox no longer hard-code page-nav back to the picker. Back uses Flatpack `ReturnTo.safe_url` on `return_to`, then on the referer, then the picker. The picker page still uses history back. Close-X is unchanged.
- An empty message center (no threads, unread filter with no matches, or no selected conversation) is one Flatpack Empty State from `_empty_inbox` in the chat card. There is no thread-list column, thread title, inline-edit, or composer. When the empty list is the unread filter, the existing unread toggle stays in the chat card header so it can be turned off. My Messages and a mount without `empty_thread:` use `inbox.empty` / `inbox.empty_unread`. A mount that sets `empty_thread:` keeps that title and hint. Opening a conversation, including a Turbo Frame click, still renders the panel.
- The unread bell toggles `?unread=1` on the current page. A thread show URL stays on that thread. The picker keeps `center` and `thread` and still targets `turbo-frame#messages-message-centers`. On, the list is unread conversations for the current person, through the same `unread:` path as `mark_read` / `unread_count`. Off, every conversation. Pressed state is `aria-pressed` and `current`. An empty filter uses `inbox.empty_unread`.
- Message centers, My Messages, and a mount inbox register the other centers with `register_page_nav` using `message_centers_path(center:)` (the picker pane). Labels use the parent recording title. The current center is left out. Recording Studio default layout draws that bucket in the page-nav `collapse: :menu` dropdown. That path keeps `plain: true`, so a host hook on `message_groups` does not run from those links. A Messages way-in uses the existing picker modal (`data-modal-id` plus `data-message-center-picker`). A host picker item in that bucket is left in place.
- The picker pane passes `plain: true` so host panel header/after hooks do not run inside `MessageCentersController`. It still passes `show_people: true` so inherited faces stay in the header.
- Thread header faces come from one Accessible avatar group (Accessible `0.69.1`) with `scope: :all`, so inherited grants on the mount or parent still show. `messages_thread_face_group` calls `recording_studio_accessible_avatars` when `hide_access` is off and `recording_studio_accessible_manage_access?` is true. Otherwise it calls `recording_studio_accessible_viewer_avatars`. `hide_access` still hides **+ Access**; it does not hide the faces. `membership_locked` still omits the people slot.

### Upgrade notes

Bump to **0.56.11**. There is no Messages migration. Pin Accessible `0.69.1` (the gemspec floor is `>= 0.69.1, < 1.0`). No host call change. No new ENV. Hosts that linked at the picker list as a full-page index still get that list, now in the `340px` sidebar beside the selected center. Hosts that registered a custom message-center `href` still use it on the modal list; page nav and the split list use `/message_centers?center=`. Hosts that passed `hide_access:` keep that option; faces still show for viewers, including inherited access. A host Messages `register_page_nav` item with picker data stays the way in. The gem does not register a second Messages link. It draws the picker modal on gem pages so the click still opens it when `content_for(:body_end)` is not yielded. `message_center_picker` still opens the same modal. A plain GET of `/message_centers` stays the two-column page.

## [0.56.10] - 2026-12-16

Inbox dashboard cards use the title as the inbox link. The See all footer is gone.

### Changed

- Every inbox card (`InboxCard`, including press-center dashboard widgets) links the card title to the full inbox. The link uses `FlatPack::Link` inside `FlatPack::Heading` in the card header, with `data-turbo-frame="_top"`. There is no See all footer.

### Upgrade notes

Bump to **0.56.10**. There is no Messages migration. Hosts that restyle the See all footer should restyle the title link instead. Remove unused `inbox_card.see_all` locale keys. No host call change. No new ENV.

## [0.56.9] - 2026-12-15

An empty conversation uses the same Flatpack Empty State as My messages.

### Changed

- An empty thread (any mount, including press-center Messages) renders `FlatPack::EmptyState` with `empty_thread` title and optional hint. The old Chat system line is gone. Live send still removes the empty wrapper.

### Upgrade notes

Bump to **0.56.9**. There is no Messages migration. Empty-thread copy is unchanged. Hosts that restyle Chat system messages for the empty thread should restyle Empty State instead. No new ENV.

## [0.56.8] - 2026-12-15

Press-center message centers can hide Access UI without locking membership, and hosts can set empty-thread copy per mount.

### Added

- `hide_access` on `RecordingStudio::Capabilities::Messages.to`, the same shape as `membership_locked` (`true`, `false`, or an array of mount keys). It hides Accessible avatars / **+ Access** on conversations under those mounts. It does not lock grants, does not wrap Accessible authorization, and does not change `membership_locked` or `exclude_locked_mounts`. Conversations still appear in My messages.
- `empty_thread:` on the same `Messages.to` call. A hash of `title:` and optional `hint:` (i18n keys or strings) replaces the empty conversation copy. Omit it to keep "Nothing here yet. Write the first line." Messages does not ship press-center empty copy.

### Upgrade notes

Bump to **0.56.8**. There is no Messages migration. Leave both options unset to keep previous screens. On a mount that inherits team access and should not show **+ Access**, pass `hide_access:` for that key. Pass `empty_thread:` when the empty conversation should say something else. Add any new i18n keys on the host. No new ENV.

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

## [0.56.7] - 2026-12-15

My messages uses one empty state when the list is empty.

### Fixed

- Hovering an outgoing message that already shows Sent or seen no longer stacks a second time under the bubble. Earlier lines still reveal their hover time. After a new send, the previous outgoing line gets its hover time back.

### Changed

- With no conversations, the panel shows Flatpack Empty State titled "No messages" and the sentence "They show up when you contact a site, when someone contacts you, or when someone starts a conversation with you."
- With the unread-only filter on and nothing unread, the title is "No unread messages right now". The same sentence stays under it. The old "Nothing here yet." system line is gone on this page.
- My messages, message groups, the message center picker, and public contact page nav no longer pass a hard-coded host-root close. The close X appears only when the page is opened with `return_to`. History back on the picker still falls back to the host root.

### Upgrade notes

Bump to **0.56.7**. There is no Messages migration. No host call change. No new ENV. Add `inbox.empty`, `inbox.empty_unread`, and `inbox.empty_hint` to each translated locale. Dummy French currently keeps the English strings. Hosts that want the close X must pass `return_to`.

## [0.56.6] - 2026-12-11

Guest public contact refuses another start from the same client address before it creates an account or sends a code.

### Added

- `config.public_contact_ip_rate_limit` (default 3) and `config.public_contact_ip_rate_window` (default 1 hour). A guest start inserts one row in `recording_studio_messages_public_contact_ip_attempts`. The count is that address inside the window, across press centers. Signed-in sends are not counted. The stored value is an HMAC-SHA256 digest from `Rails.application.key_generator`. The raw address is not stored.
- Over the limit, the in-frame contact form renders again with "Too many messages from your network. Please try again later." The status is 429. The typed name, email, and message stay in the form. No account is created and no code email is sent.

### Upgrade notes

Bump to **0.56.6**. Run `db/migrate/20261211120000_create_recording_studio_messages_public_contact_ip_attempts.rb`. The table is `recording_studio_messages_public_contact_ip_attempts`. Leave the two new settings unset for 3 guest starts per hour per client address, or set them. Add `errors.public_contact_ip_rate_limited` to each translated locale.

The limit uses `request.remote_ip` only. The host decides which proxies to trust (`config.action_dispatch.trusted_proxies`). A host behind Cloudflare must trust that proxy so `remote_ip` is the visitor, not the edge. This gem does not read `X-Forwarded-For` or `CF-Connecting-IP` itself.

## [0.56.5] - 2026-12-11

A failed verification-code email stays on the public contact form.

### Fixed

- When sending a public contact verification code raises `Errno::ECONNREFUSED`, `Net::OpenTimeout`, `Net::ReadTimeout`, or a `Net::SMTPError`, the contact form renders again inside the `public_contact_<mount id>` turbo frame with status 422. The alert reads "We couldn't send your verification code. Please try again." The guest's name, email, and message stay in the fields.
- That failure rolls back the new account, the code, and the pending contact, drops the send-limit cache entries from the attempt, and reports the error with `Rails.error.report(error, handled: true)`. The same email can be submitted again.

### Upgrade notes

Bump to **0.56.5**. There is no Messages migration. No host call change. No new ENV.

## [0.56.4] - 2026-12-11

See all on the inbox card still leaves a dashboard widget turbo-frame, and a framed click now proves it.

### Fixed

- The inbox card See all link, and each conversation row on that card, keep `data-turbo-frame` set to `_top`. A lazy dashboard widget frame such as `recording_studio_dashboard_home_press_center_messages` no longer keeps the visit. The message center has no matching frame, so without `_top` Turbo shows "Content missing" in the widget.

### Upgrade notes

Bump to **0.56.4**. There is no Messages migration. See all and the card rows already targeted `_top` in 0.56.3. The href and the label stay the same. No host call change. No new ENV.

## [0.56.3] - 2026-12-10

The inbox card See all link opens the full inbox from inside a surrounding turbo-frame.

### Fixed

- The inbox card See all link sets `data-turbo-frame` to `_top`, the same as a card row, so the visit leaves a surrounding turbo-frame.

### Upgrade notes

Bump to **0.56.3**. There is no Messages migration. See all on an inbox card leaves a surrounding turbo-frame. The href and the label stay the same. No host call change. No new ENV.

## [0.56.2] - 2026-12-10

The public contact form is one partial for the web page and for an MCP Apps / MCP UI widget.

### Added

- `public_contact_mcp_form(mcp_form:, mcp_record_id_key:, mcp_form_class: nil, mcp_label_class: nil, title: nil, submit_label: nil)` on `PublicContactMcpHelper`. It renders the same `public_contacts/_form` partial with `mcp: true`. It needs no mount and does not look up tag or source tokens. The host passes `mcp_form:` (the widget form name) and `mcp_record_id_key:` (the `$record` key for the id field and the label span). Optional `mcp_form_class:` and `mcp_label_class:` are CSS hooks the host owns. Messages ships `id`, `tag_token`, and `body`, plus `data-mcp-result="local"`, `action="#"`, `hidden`, and no CSRF.
- `public_contact_form` is unchanged from 0.56.1.

### Changed

- `_form.html.erb` takes `mcp:` the same way Lists' `_add_to_list.html.erb` does (`local_assigns[:mcp] == true`). The web helper omits it, so the HTML matches 0.56.0.

### Upgrade notes

Bump to **0.56.2**. There is no Messages migration. Include `RecordingStudioMessages::PublicContactMcpHelper` on the widget host. Pass the host's form name and record id key. CSS classes stay on the host. Leave the public web `public_contact_form(mount)` call as it is. No new ENV.

## [0.56.1] - 2026-12-10

The message center picker back control returns to the previous page. A direct visit still goes home.

### Changed

- The picker omits `back_href`. Flatpack page nav treats that as history back and sets `fallback_url` from `anchor_href` (the host root) when history length is 1 or less or the referrer is cross-origin. The close control still goes to the host root.
- The back tooltip is `page_nav.back` ("Back").

### Upgrade notes

Bump to **0.56.1**. There is no Messages migration. Add `page_nav.back` to each translated locale. `page_nav.home` is unused by the picker and can stay. The gemspec floor stays `flat_pack >= 0.1.349`.

## [0.56.0] - 2026-12-09

The composer shows a message as soon as you send it. Enter can send the next line while the first is still going out.

### Added

- `client_token` on `recording_studio_messages`, with a unique index. `send_message` takes `client_token:`. The composer sets a UUID on each send. The same token returns the message already saved. `after_send` and notify do not run again. A unique-index race is rescued and returns that message.
- Copy key `composer.sending` ("Sending").

### Changed

- Enter or Send clears the field when Turbo has read the form and appends a pending bubble: a Flatpack spinner beside the text, then "Sending". A picked image sits under that text, in the same frame as a sent image. The post is still one Turbo Stream form request.
- A successful stream replaces `pending-<token>` with the message partial ("Sent {time}"), drops the previous outgoing line's status, and inserts a date or time divider when the thread would have. It does not replace the message list. A send with no token still replaces the list and the composer.
- Any failed send (422, 5xx, or a network error) removes the pending bubble and puts the text back. There is no failed bubble. Further queued sends are not posted.
- Several sends in a row leave in order through a client queue. An empty draft does nothing.

### Fixed

- A pending bubble matches the sent bubble in height, padding, and spacing. The text is one line, with the spinner beside it. A pending image sits under the text, where a sent image sits.

### Upgrade notes

Bump to **0.56.0**. Run `db/migrate/20261209193000_add_client_token_to_recording_studio_messages.rb`. It adds a nullable `client_token` and a unique index. Existing rows stay null. Add `composer.sending` to each translated locale. Hosts that do not pass `client_token` keep the previous list-and-composer Turbo Stream. No new ENV.

## [0.55.2] - 2026-12-09

The unread filter button shows a Flatpack tooltip.

### Changed

- The round unread filter sits in the same `shrink-0` Flatpack tooltip as New message, placed on the bottom. The text is `messages_unread_filter_label`: "Show unread only" until the filter is on, then "Show all". The button keeps that string as `aria-label` and `title`.

### Upgrade notes

Bump to **0.55.2**. There is no Messages migration. Hosts that already load Flatpack need no extra step. The gemspec floor stays `flat_pack >= 0.1.349`.

## [0.55.1] - 2026-12-09

A long conversation name fills the header and ends in an ellipsis. A rounded composer stays a pill until the draft wraps.

### Changed

- Development and the dummy pin Flatpack `v0.2.32`.
- The message group title inline edit no longer passes `min-w-0`. `Chat::Header` already gives that column `min-w-0 flex-1`.
- The header title inline edit stays on one line. Flatpack's surface uses `pre-wrap`, which would wrap a long name inside the truncated heading. The panel pins `nowrap` and an ellipsis on that surface.

### Fixed

- Flatpack `v0.2.32` gives the header title the free width. A long name stays on one line and ends in an ellipsis. The inline edit keeps its pencil.
- Flatpack `v0.2.31` keeps a rounded chat field a one-line pill. Once the text wraps, the corners soften and the padding grows so no line is clipped. The + and send controls sit on the last line.

### Upgrade notes

Bump to **0.55.1**. There is no Messages migration. Pin Flatpack `v0.2.32` and reload Flatpack CSS and JavaScript. Do not rebuild Tailwind. Do not rerun `flat_pack:install`. The gemspec floor stays `flat_pack >= 0.1.349`.

## [0.55.0] - 2026-12-09

A conversation keeps a title only when someone types one. Everyone else sees a name built for them.

### Added

- `group_title:` on `RecordingStudioMessages.register_message_center`. The callable takes `(group, viewer)` and returns a string or nil. A string is that center's name. Nil uses the gem default. A stored title still wins. This is per message center, not an app-wide hook.
- `RecordingStudioMessages::GroupTitle.for(group, viewer:)` resolves the name: stored title, then that center's rule, then the gem default.
- Copy keys `group.title_pair` (`"%{a} x %{b}"`) and `group.title_more` (`"%{a}, %{b} +%{count}"`).

### Changed

- `recording_studio_message_groups.title` is nullable. The presence check is gone. A blank rename clears the stored title.
- Public contact and `create_group` no longer store a generated title. A guest's submitted name is still written to their profile.
- Inbox rows, the panel header, the page heading, notification `conversation` params, and API conversation `title` use `GroupTitle`. Each recipient gets their own conversation name.
- The mount list sorts by latest activity, then recording id. The visible name depends on who is looking, so it is not the tie-break.
- Names use `RecordingStudioMessages::ActorName`, which prefers `RecordingStudioUser.display_name_for` and then the email prefix. Message bubbles use the same resolver.

### Upgrade notes

Bump to **0.55.0**. Run `db/migrate/20261209180000_allow_blank_title_on_recording_studio_message_groups.rb`. It allows a null `title`. It does not rewrite existing rows. A title already stored still wins.

Leave `group_title:` unset and a center uses the gem default. Pass it where you register that center:

```ruby
RecordingStudioMessages.register_message_center(
  :inbox,
  parent_type: "Mailbox",
  group_title: ->(group, viewer) { nil }
)
```

Two people read `"%{a} x %{b}"` (the other person, then the viewer). Three or more read `"%{a}, %{b} +%{count}"`, with the viewer counted in the remainder. Add `group.title_pair` and `group.title_more` to each translated locale.

Press Centers `MessageConversation#ensure_messages!` still creates the oldest group with the press center title and renames it whenever the stored title differs. That stored title still wins, so the rename still replaces a computed name and a later rename. Stop calling `rename_group` from `align_message_group_title!` when a person's name should stick. To show the press center name only until someone renames the conversation, omit `title:` on create and register `group_title:` instead of renaming.

## [0.54.1] - 2026-12-09

Enter sends one message. A rejected send leaves the draft in the field. A long draft scrolls with no bar.

### Fixed

- The composer ignores a second submit while a send is in flight, so a repeated Enter does not post twice. A successful turbo stream still replaces the list and the composer, and the composer clears the field when that stream succeeds.
- A rejected send on a turbo-stream request responds with `422` and updates only `conversation-<id>-composer-error`, so the draft stays. An HTML request still redirects with the alert. An authorization denial still redirects for both formats, with the existing alert.
- The message field uses Flatpack's `fp-scrollbar-hidden` (`scrollbar-width: none` and `::-webkit-scrollbar { display: none }`). It still scrolls past `max-h-32`.
- Picked images sit in the composer as 64px square thumbnails (`h-16 w-16`, `object-cover`, `rounded`) in a wrapping row. The remove control sits on the top-right of each thumbnail. Other picked files stay chips in that row. Sent attachments still use `Chat::Attachment`.

### Upgrade notes

Bump to **0.54.1**. There is no Messages migration. Hosts that already load `flat_pack/application` get the hidden scrollbar. A turbo-stream client that expected a redirect when a send was rejected now gets `422` and a stream that updates `conversation-<id>-composer-error`.

## [0.54.0] - 2026-12-09

Hosts can set MCP and OpenAPI titles when they place messages tools.

### Added

- `RecordingStudioMessages::Api.place` accepts `titles:`, a hash of action key to title string. Each value replaces that action's default title on the registered endpoint. OpenAPI `title` and `summary`, and MCP tool titles, read that metadata. Tool names, routes, roles, schemas, and descriptions stay as they are. An unknown action key raises `RecordingStudioApi::ConfigurationError` at placement, the same as unknown `names:` or `descriptions:` keys.

### Upgrade notes

Bump to **0.54.0**. There is no Messages migration. `titles:` is optional. Omit it to keep the current generic titles. Pass only the actions you want to retitle. Keys are Catalog action names (`contact`, `list_conversations`, `rename_group`, `mark_read`, `unread_count`), not advertised tool names.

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

## [0.53.0] - 2026-12-09

Picked images and files show in the composer before they send. A message that is only an image still lands in the bubble.

### Fixed

- The composer listens for `change` on `message[files][]` and previews the pick in the attachments slot. An image uses `FlatPack::Chat::Attachment` with a thumbnail from `URL.createObjectURL`. The URL is revoked when that preview is removed and when the send succeeds. Another file uses a removable chip with the file name. Removing a preview rebuilds `input.files` with `DataTransfer`, so the removed file is not posted. A successful send, or the turbo stream that replaces the composer, clears the previews. The form still posts multipart. It does not call chat-sender `submit`. **Upload files or images** is a label for that file input, so the picker opens without chat-sender or the dropdown re-dispatching the click.
- `attach_files!` runs inside `trusted_write(action: :send_message)`, the same marker as the line. A host write policy that allows an attachment only while that marker is set no longer rolls the message back.
- `message_attachments_for` logs the error when attachment lookup raises, then returns `[]`.

### Upgrade notes

Bump to **0.53.0**. There is no Messages migration. Add `composer.remove_file` ("Remove") to each translated locale. Hosts that already allow non-message writes without the marker see the same sends. Hosts that require `trusted_write_context` for an attachment write now allow that write during send.

## [0.52.1] - 2026-12-09

My Messages, a message center inbox, and the message center picker show the core page nav back chevron.

### Fixed

- My Messages always draws `flat_pack_page_nav`, including when the open conversation is plain. The index back link goes to the message center picker. The tooltip is the picker title (`message_center_title`, from config or `message_centers.title`). A conversation still backs to My Messages. A plain panel still hides the people list and host panel hooks.
- A mount inbox (`message_groups#index`) backs to that same picker with the same tooltip. A conversation on that inbox still backs to the inbox.
- The picker backs to the host root. The tooltip is `page_nav.home` ("Home").
- Development and dummy pin Flatpack `v0.2.30`. A chat bubble shows an apostrophe once. `'` no longer shows as `&#39;`.

### Upgrade notes

Bump to **0.52.1**. There is no Messages migration. Pin Flatpack `v0.2.30` so chat bubbles keep that apostrophe fix. The gemspec floor stays `flat_pack >= 0.1.349`. The close control still goes to the host root. Plain conversations still omit the people list and host panel hooks.

## [0.52.0] - 2026-12-08

The public contact dialog loads its form with the page. Each dialog on a page has its own frame.

### Added

- `public_contact_modal_frame(mount, introduction:, submit_label:, tag_token:, source_token:)` renders the contact Turbo Frame with an eager `src`. That URL is the same one the button uses. The frame id is `public_contact_` plus the mount id. `public_contact_mount_frame_id(mount)` returns that id for the button's `data-turbo-frame`.
- `public_contact_modal` uses that frame. The button still has `href` and `data-turbo-frame`. A click reloads the frame. The form already on screen stays visible until the next step arrives.

### Changed

- A modal request accepts Turbo-Frame `public_contact` and `public_contact_` plus a mount id. The response frame, the form, the code step, and "Send it again" use the id that was requested. `public_contact_frame_id` still returns `public_contact`. The dialog script that hides the title matches both ids.

### Upgrade notes

Bump to **0.52.0**. There is no Messages migration. Hosts that call `public_contact_modal` get the eager form with no change. Hosts that render their own frame can adopt `public_contact_modal_frame(mount, introduction:, submit_label:, tag_token:, source_token:)` so the form loads before the dialog opens. Point the button's `data-turbo-frame` at `public_contact_mount_frame_id(mount)`. A frame that stays `public_contact` still works. The frame loads immediately, including while the dialog is hidden.

## [0.51.1] - 2026-12-08

A conversation row on a dashboard inbox card opens that conversation.

### Fixed

- `InboxCard` sets each row link to `data-turbo-frame="_top"`. A My messages card opens `/my_messages/:id` as a full page. A mount card opens that message center's conversation the same way. Sidebar rows on `/my_messages` still request a Turbo Stream. Sidebar rows on a message center still target `messages-message-center-panel`.

### Upgrade notes

Bump to **0.51.1**. There is no Messages migration. No host change is required.

## [0.51.0] - 2026-12-08

A published press center can be contacted from the API, and public contact shares one rate limit across the web form and that action.

### Added

- `contact` on the `:press_center` preset. The endpoint is `<at>_contact`, `POST <at>/:id/contact`, role `:view`, with `target: :public_published`. A signed-in visitor with `:view` on their own workspace can contact a published press center. That role does not open other conversations or send into an existing group. Sending into a group still needs Accessible `:edit` on that MessageGroup. Pass `body`. Pass `tag_token` when the host signed a kit tag. An MCP OAuth user token passes that person as `current_actor` (`access_grant.actor`). A client-credentials token with no person is refused with "Sign in to contact this press center." The action calls `begin_public_contact` and returns `conversation` and `message`. It does not email a code. A cross-workspace id that is missing, unpublished, or the wrong type returns the same 404 as an id that does not exist.
- `config.public_contact_rate_limit` (default 5) and `config.public_contact_rate_window` (default 1 hour). `PublicContact.fulfill!` counts one row in `recording_studio_messages_public_contact_sends` per mount. The same `PublicContactIntent` counts once. Over the limit, web and API both say "You've sent too many messages to this press center. Try again later." The API status is 422.

### Upgrade notes

Bump to **0.51.0**. Hosts need `recording_studio_api` >= 1.28.0. A `:press_center` placement passes `target: :public_published`, which that release understands. Hosts must set `config.root_type` on each API (required since API 1.26). Hosts must remove `api_management_authorization_required`. API 1.26 no longer accepts it. The dummy sets `config.root_type` to `"Workspace"`.

Run the new migration. Dependents such as featured_in must install this version and run `db/migrate/20261208120000_create_recording_studio_messages_public_contact_sends.rb`. The table is `recording_studio_messages_public_contact_sends`.

`public_contact_rate_limit` and `public_contact_rate_window` are optional. Leave them unset for 5 messages per hour per press center mount.

Press Centers places `contact` by using the `:press_center` preset, and registers `RecordingStudioApi.register_public_target_check` for the published parent type. Messages does not register that check and does not choose recipients. Recipients stay on `public_contact_recipient_resolver`. A placement with no preset does not include `contact`.

## [0.50.1] - 2026-12-08

Inbox cards load the latest line, its sender, and the people on each row from one batched read. A longer list does not add a query per row. The row text stays the same.

### Changed

- `InboxPage` still picks one latest message per conversation with `DISTINCT ON (parent_recording_id)`. That query now preloads the message recordable, the root recording, and the message events with their actors. Inbox rows read the sender from those events. They do not look up an event or an actor once per row.

### Upgrade notes

Bump to **0.50.1**. There is no Messages migration. No action is needed. Row titles, previews, senders, unread dots, and avatars stay the same.

## [0.50.0] - 2026-12-08

Placed messages API actions declare a 200 JSON response schema, so MCP docs show each tool's output.

### Added

- `RecordingStudioMessages::Api.place` sets `openapi[:responses]` `200` for every Catalog action. The schema is the JSON that the handler returns. Shared shapes are a conversation (`id`, `type`, `root_id`, `parent_id`, `created_at`, `title`), a message (those recording fields plus `body`), a conversation list (`records`, `after_id`), a message list (`records`), an unread count (`unread_count`), and the conversation after mark read (the conversation fields, with no read cursor). A field that can be null uses a type array that includes null. Each object sets `additionalProperties` to true.

### Upgrade notes

Bump to **0.50.0**. There is no Messages migration. No action is needed. Bump the pin to see the schemas in OpenAPI and MCP docs. Tool names, routes, inputs, handlers, and access are unchanged.

## [0.49.0] - 2026-12-07

`send_message` can name who is notified, that fan-out runs in a job after commit, and a mount can supply send hooks.

### Added

- Optional `recipients:` on `RecordingStudioMessages.send_message` and `Services::NotifyGrantedActors`. Pass a list of actors. Each named person is notified only when they still have Accessible `:view` on the conversation. The sender is always left out. `nil` (the default, including omitting the argument) keeps today's fan-out: every other direct grant on `:members`, everyone with effective `:view` on `:inherited`. An explicit empty list `[]` notifies nobody, never falls back to that set, and does not enqueue `NotifyGrantedActorsJob`.
- `RecordingStudioMessages::NotifyGrantedActorsJob` runs that fan-out after the send commits. The request passes ids (recording ids and GlobalIDs), not records. The job re-checks Accessible `:view` before filing. If `ActiveJob::EnqueueError` is raised, the line is still saved, the error is logged, and the request does not raise. Missing GlobalID records are skipped. Notices still go through `RecordingStudioNotifications.notify_each` inside the job. Notifications `notify_fan_out` is a named recipient-scope API, not a recipient list, so this gem does not wrap it.
- Optional `recipients:` and `after_send:` callables on `Messages.to`, next to `contacts:` and `membership_locked:`. Every send (chat composer, API, MCP, `create_group` opening line) goes through `Services::SendMessage` / `SendMessagePersist`. The resolver is notify-only and does not change `create_group` grants. It is called with `message`, `actor`, `group`, and `mount`. `nil` keeps the default set. `[]` notifies nobody and skips the job. An explicit `recipients:` argument on `send_message` wins. A value that is not callable raises `ArgumentError`. `after_send` is called with `message`, `actor`, and `group` at the end of `write!`, still inside the same `Message.transaction`, before the notify job is enqueued. There is no group row lock on send today.

### Upgrade notes

Bump to **0.49.0**. There is no Messages migration.

1. Hosts that call `send_message` can pass `recipients:` when they already know who should be notified (for example assigned staff plus the customer). Omit it, or pass `nil`, for the previous everyone-with-view behavior. Pass `[]` when the line should notify no one.
2. Run an ActiveJob backend. `send_message` (including the opening line from `create_group`) enqueues `NotifyGrantedActorsJob` after commit and returns without waiting on notices, unless the resolved recipient list is empty. Inline `:async` is enough in development. Production needs a real backend and a worker.
3. To resolve recipients or run host work on every send, pass `recipients:` and/or `after_send:` on `Messages.to`. Omit both to keep previous send behavior.

## [0.48.1] - 2026-12-07

Inbox, mark read, and the message center list load fewer rows. The chosen message and the labels stay the same.

### Changed

- `InboxPage` selects the latest message per conversation with Postgres `DISTINCT ON (parent_recording_id)`, ordered by `created_at` then `id`, and preloads that row's recordable and root recording.
- `latest_message_recording` returns that newest row without the thread preloads. `mark_read` and the mount inbox ready check use it. `message_recordings` still preloads the recordable and events for the open thread.
- Message center rows preload the parent recordable only when the registry entry has no label.

### Upgrade notes

Bump to **0.48.1**. There is no Messages migration. The inbox latest-message query uses Postgres `DISTINCT ON`.

## [0.47.2] - 2026-12-07

Press Center MCP copy names the start tool only when that tool is placed.

### Changed

- MCP `send_message` copy still says it does not start a conversation. It names `<at>_start_conversation` only when `create_group` is among the placed sibling tools. Otherwise that "Use X to start one" sentence is omitted.
- MessageGroup type copy still says "or start one with Start conversation" when `create_group` is placed. When it is not, that clause is omitted.

### Upgrade notes

Bump to **0.47.2**. There is no Messages migration. Tool names are unchanged. A host that places `:press_center` without `create_group` no longer sees start-tool wording in MCP send or MessageGroup copy. A host that leaves the start tool registered but off an MCP `include_tools` list still sees that wording; that list is not visible to Messages.

## [0.47.1] - 2026-12-04

The Press Center `send_message` tool title is "Reply to message".

### Changed

- `preset: :press_center` still names `send_message` as `reply_message`. The visible title is "Reply to message". Support stays "Reply". My Messages stays "Reply to message".

### Upgrade notes

Bump to **0.47.1**. There is no Messages migration. The advertised tool is still `<at>_reply_message`.

## [0.47.0] - 2026-12-04

Notice copy is registered on the notification type. Notifications 0.25.0 is required.

### Changed

- `:message_received` and `:message_received_personal` each register one title, `notices.title` ("New message"), and `notices.body` for the line truncated to 120 characters. Params are `conversation` and `body`. `sample_params` covers both. Each type has a `trigger` sentence.
- `:message_received_staff` is the notice filed on `admin_notification_root` when that root is not the conversation root. Its body is the conversation name. It does not store the line. The old missing `body_key` is gone, because registration now requires a body key.
- `send_message` and `create_group` take optional `notification_type:`. The key must already be registered and must declare `conversation` and `body`. Messages notifies with those params and does not pass `title_key:` or `body_key:`. The staff type is unchanged by this argument.
- The gemspec requires `recording_studio_notifications` `>= 0.25.0, < 1`. Development and the dummy pin Notifications `v0.25.0` and Users `v0.47.0`. The Users floor in the root Gemfile stays `>= 0.39.0`.
- Opening a conversation marks every unread notice for that conversation read, including a caller-supplied type.

### Upgrade notes

Bump Messages, Notifications, and Users together when Users is loaded. There is no Messages migration and no data migration.

1. Drain queued notify and fan-out jobs first. A queued job that still includes `title_key:` raises.
2. Install Messages **0.47.0** and Notifications **0.25.0**. If the host loads Users, install Users **0.47.0** in the same deploy. Set `config.mail_from` or the host mailer default. Update the host `rack` gem to **3.2.9** or newer.
3. Add trigger keys, `notices.title`, `notices.staff_body`, and `notifications.message_received_staff` to each translated locale. Delete the four old title keys. The title is now the fixed sentence "New message".
4. A host that registers `:message_received` itself must pass `title_key:`, `body_key:`, `trigger_key:`, `params:`, and `sample_params:`.

## [0.46.0] - 2026-12-04

The advertised Press Center send tool is `<at>_reply_message`.

### Changed

- `preset: :press_center` names `send_message` as `reply_message`. The advertised tool is `<at>_reply_message`. `<at>_send_message` is gone. The internal action stays `send_message`. The HTTP path and the title Reply stay.

### Upgrade notes

Bump to **0.46.0**. There is no Messages migration.

Call `<at>_reply_message` instead of `<at>_send_message`. Support stays `reply`. My Messages stays `send_my_message`.

## [0.45.2] - 2026-12-03

The My Messages `send_my_message` tool title is "Reply to message".

### Changed

- `preset: :my_messages` still places `send_my_message`. The visible title is "Reply to message".

### Upgrade notes

Bump to **0.45.2**. There is no Messages migration. The tool name is still `send_my_message`.

## [0.45.1] - 2026-12-03

Press Center `send_message` uses the same visible title as Support.

### Changed

- The `:press_center` title for `send_message` is **Reply**. The tool name stays `send_message`. `start_conversation` is unchanged.

### Upgrade notes

Bump to **0.45.1**. There is no Messages migration.

OpenAPI and MCP copy for that Press Center action now say Reply. Hosts that overrode the title keep their override.

## [0.45.0] - 2026-12-03

Message notices and preference labels store translation keys. Notifications 0.23.0 rejects `label:`, `description:`, `title:`, and `body:`.

### Changed

- `:message_received` and `:message_received_personal` register `label_key` and `description_key`. The strings stay in `recording_studio.messages.notifications.*` and are not resolved at boot.
- A notice stores `title_key`, optional `body_key`, and `params`. Named conversations use `notices.workspace_title_named` or `notices.personal_title_named` with `conversation`. A blank name uses the untitled key. The preview is truncated to 120 characters and stored as `params` `body` under `notices.body` (`%{body}`). Ticket-root and personal notices include that preview. An admin-root notice omits `body_key`.
- The gemspec requires `recording_studio_notifications` `>= 0.23.0, < 1`. Development and the dummy pin `~> 0.23` at tag `v0.23.0`.
- Development and the dummy pin Accessible `~> 0.65` at tag `v0.65.2`, and Users at tag `v0.46.0`. The gemspec floor for Accessible stays `>= 0.44.0, < 1.0`. The development Users floor stays `>= 0.39.0`. Users stays out of the gemspec. The dummy copies Users migration `20261202040000`, which adds nullable `users.pending_profile_attributes`.

### Upgrade notes

Bump Messages and Notifications together. There is no Messages migration.

1. Install Messages **0.45.0** and Notifications **0.23.0**.
2. Run `bin/rails generate recording_studio_notifications:migrations`, then `bin/rails db:migrate`. Migration `20261203010000` deletes every notification, delivery, and reply. Preference rows stay. `down` is irreversible. This is a pre-launch cutover. Saved sentences cannot become keys.
3. Add `notices.body: "%{body}"` under `recording_studio.messages` in every host locale that translates this gem. The four title keys stay.

The gemspec still allows Accessible `0.44.0`. A host that also installs Users `0.46.0` needs Accessible `0.64.0` or newer, because that is Users' floor. Users `0.46.0` adds nullable `users.pending_profile_attributes`. Run `bin/rails generate recording_studio_user:migrations` for that column. Messages does not ship it. Users `0.46.0` also refuses a grant to an unconfirmed user. Confirm the person before granting access.

## [0.44.0] - 2026-12-01

Customer-facing strings that were still hard-coded now come from `config/locales/en.yml`.

### Changed

- `:message_received` and `:message_received_personal` preference labels and descriptions come from `recording_studio.messages.notifications.*`.
- Workspace notice titles come from `notices.workspace_title` and `notices.workspace_title_named`, the same shape as the personal titles.
- The inbox card unread label has `one` and `other`.
- Seen-by and unknown-recipient copy join names with `to_sentence` and pick `one` or `other`. Two unknown people read "aren't" in English.
- Public contact treats a submit label as the default only when it equals `contact.submit` in the current locale.
- Removed unused OTP strings: `contact.code`, `contact.next`, `contact.resend`, `contact.verify_intro`, `errors.already_sent`, `errors.code_mismatch`, and `flashes.code_resent`.

### Upgrade notes

Bump to **0.44.0**. There is no Messages migration.

Copy the new keys into each host locale, including the plural forms. Drop the seven removed keys if you copied them. `config.message_center_*` strings stay the same in every language. Leave them unset to translate the picker in YAML.

Seen-by and unknown recipients use `to_sentence`. Translate `support.array` connectors in the host locale. The gem ships English only and does not include those connectors.

## [0.43.0] - 2026-11-30

A message center picker lists the message centers a person can open.

### Added

- `RecordingStudioMessages.message_centers` returns kept message center mounts the actor can open. The default check is the same one the inbox uses: view on the parent. Pass `root:` to keep one root. Mounts that were never created are left out.
- `RecordingStudioMessages.unread_count(actor:, mount_recording:)` counts unread conversations on that mount with the same query as the API.
- `register_message_center` sets the label, hint, icon, link, order, and access check for a mount key. A hint can be a string or a proc that receives the parent. An unregistered mount uses the parent name, or "Messages", the inbox icon, and the gem inbox path.
- My Messages is the first row for a signed-in person. Its unread count leaves out conversations already counted on the listed mounts.
- `/message_centers` is the list page. `message_center_picker` renders a Messages button that links there and opens a small modal when JavaScript is available.
- Title, My Messages label, My Messages hint, the button label, and the empty state are configurable. With no rows, the page and the modal show the empty line.

### Upgrade notes

Bump to **0.43.0**. There is no Messages migration.

Call `message_center_picker` where the button should sit. Register each mount key you want to name. Leave a key unregistered and it still shows, using the parent name and the gem inbox path.

```ruby
RecordingStudioMessages.configure do |config|
  config.message_center_title = "Messages"
  config.message_center_mine_label = "My Messages"
  config.message_center_mine_hint = "Personal messages"
  config.message_center_empty = "Nothing here yet."
end

RecordingStudioMessages.register_message_center(
  :support,
  parent_type: "Workspace",
  label: "Studio help",
  hint: ->(parent) { parent.recordable.name },
  icon: "lifebuoy",
  position: 20
)
```

Pass `root:` into `message_center_picker` when the modal should follow the current root. The page at `/message_centers` lists every center the person can open.

## [0.42.1] - 2026-12-01

The messages inbox card stays hidden until a conversation in that source has a message.

### Fixed

- `:messages_inbox` is shown only when `mine` or the mounted message center has a conversation with `last_message_at` set. Preview rows and the unread badge skip groups that have no messages. Those placeholder groups stay on the message center.

### Upgrade notes

Bump to **0.42.1**. There is no Messages migration.

A dashboard widget or `messages_inbox_card` whose conversations have no messages now renders nothing. The card appears once a message is sent, and that conversation is the row.

## [0.42.0] - 2026-11-30

Read-only Message centers section for site admins.

### Added

- Admin section `message_centers` lists message centers, conversations, and contact requests. It does not show message text or files, and it has no send, rename, delete, or access controls.
- Overview charts for messages sent, conversations started, contact requests, and contact request status, from the existing operations metrics.

### Upgrade notes

Bump to **0.42.0**. There is no Messages migration.

Install Recording Studio Admin and add `section :message_centers` on the admin root. The section is site-wide and read-only. A conversation's Open link appears only when the messages engine is mounted.

## [0.41.2] - 2026-11-26

API start names conversations from `subject` or `title`, or from the people on the thread, and refuses unknown recipients.

### Fixed

- `create_group` / start conversation (`Api::Actions::CreateGroup`) returns 422 `invalid_action_input` when any recipient is unknown, invalid, or off the contacts list. The message names those recipients. Nothing is created. A start with no recipients, or with recipients ignored because the mount has no `contacts:`, is still not an error.
- Untitled API starts no longer take the OAuth client name. They use `subject` or `title` when present, otherwise the recipients' display names (`Contacts.display_name`). A start that omits recipients (no contacts list) uses `New conversation`.

### Upgrade notes

Bump to **0.41.2**. There is no Messages migration.

Send `subject` or `title` on start conversation when you want a chosen name. Otherwise the conversation is named after the people you added.

Unknown recipients return 422 and name the bad entries. Fix the list and retry. Mounts with no `contacts:` still ignore a recipients list.

## [0.41.1] - 2026-11-26

My Messages drops membership-locked support threads, and press-center start works without a contacts list.

### Fixed

- `my_group_recordings` and `unread_count` omit conversations whose message center is `membership_locked` (RS Support mounts). My Messages list, unread, read, reply, and mark read use that same relation, so a support ticket cannot stick unread in the inbox. Support tools still list those threads.
- API start on a mount with no `contacts:` callable omits `recipients` (even if the caller sent a list) and sends the opening `body`. The owner grant uses the same ancestor admin as recipient grants, so a press contact with `:edit` can open the thread. Mounts that still declare `contacts:` keep the 0.41.0 rule: a missing or empty list returns 422 `Pick who this goes to.`

### Upgrade notes

Bump to **0.41.1**. There is no Messages migration.

My Messages no longer lists or counts membership-locked support-center threads. Open those on Support.

If a press-center message mount has no `contacts:`, start conversation with `body`. Recipients are not required there.

## [0.41.0] - 2026-11-24

Start conversation matches the web form, and the two list tools say which conversations they cover.

### Fixed

- API start (`<at>_start_conversation`, and any placement of the start action other than `:support`) rejects a missing or empty `recipients` list and a missing `body`. The response is 422. The messages match the web form: `Pick who this goes to.` and `Write a message.` Nothing is created, and the opening body is not dropped.
- A `:support` request that sends a `body` and omits `recipients` returns that same 422 instead of opening a conversation and dropping the body.

### Changed

- Press-center list, read, and send descriptions say they cover that one press center and point at `list_my_messages`.
- `list_my_messages`, read, and send descriptions say they cover every message center and point at `<at>_list_conversations`.

### Upgrade notes

Bump to **0.41.0**. There is no Messages migration.

Send `recipients` and `body` on start conversation. A missing or empty list returns 422 `Pick who this goes to.` A missing body returns 422 `Write a message.` A title alone no longer opens a press-center conversation.

`:support` open request still accepts a title when `recipients` and `body` are both omitted. Send `recipients` and `body` together when that request adds people.

`create_group` without `recipients:` is unchanged. Public contact still opens a group that way, then grants and sends on its own.

`list_my_messages` is the actor's conversations across every message center. `<at>_list_conversations` is one press center. Hosts that already place `:press_center` or `:my_messages` keep those tool names.

## [0.40.0] - 2026-11-23

My Messages MCP tools for the personal inbox.

### Added

- `preset: :my_messages` places `list_my_messages`, `read_my_messages`, `send_my_message`, `mark_my_message_read`, and `count_unread_my_messages`. Omit `mount`. `at` is the path segment. The endpoint names stay those five tools.
- The list uses `my_group_recordings`. The unread count uses `unread_count`, the same number as the HTML inbox badge. Read uses `message_recordings`. Send uses `send_message`.
- When Recording Studio MCP is loaded, `McpCopy` registers those endpoints and `McpCopy.tool_names` includes them. `:support` stays off that list.

### Upgrade notes

Bump to **0.40.0**. There is no Messages migration. This gem still does not depend on MCP. Nothing is placed on a host by default.

Place the inbox on the API that should expose it:

```ruby
RecordingStudioMessages::Api.place(
  api: :public,
  at: :my_messages,
  preset: :my_messages
)
```

Add the tools to the host `include_tools` list. `tool_names` also returns any `:press_center` tools already placed on that API.

```ruby
include_tools: [
  *RecordingStudioMessages::McpCopy.tool_names
]
```

List, read, mark read, and the unread count need `:view` on the conversation. Send needs `:edit`. A conversation in another root, with no grant, is not found. Hosts that already place `:press_center` keep those endpoint names.

## [0.39.0] - 2026-11-23

Named MCP tools for press-center message endpoints.

### Added

- `RecordingStudioMessages::McpCopy` registers named Recording Studio MCP 0.45.2 tools when that gem is loaded. This gem still does not depend on MCP. It also registers show-only type copy for `Message`, `MessageGroup`, and `MessageMount`.
- Press-center placements (`preset: :press_center`) become tools under the **Press Center Messages** doc group (`tag.group` Press Center). Tool names match the live endpoint names (`press_center_messages_*` on hosts that place `at: :press_center_messages`, `press_centers_*` in the dummy). MCP tool copy shares the press-center format templates and adds that those tools return Message center not found when the press center has no message center yet. That copy has no Access wording.
- `:support` placements stay off MCP. Support wraps those endpoints. Messages still registers no API endpoints on its own.

### Changed

- `:press_center` OpenAPI tags are **Press Center Messages**. Endpoints set `tag.group` Press Center, used by MCP tool docs. Press-center OpenAPI description strings are unchanged.

### Upgrade notes

Bump to **0.39.0**. There is no Messages migration. Pin Recording Studio MCP `0.45.2` or newer when the host exposes MCP. Place `:press_center` on `:public` or `:operations` the same way as the JSON API; tools follow that API. Hosts that already place a press-center surface do not rename endpoints. Nothing is placed on a host by default.

## [0.38.1] - 2026-11-20

Opening a My Messages conversation keeps that conversation on the sidebar when it is older than the first page.

### Fixed

- `GET /my_messages/:id` shows that conversation as the first sidebar row and marks the row as the current page (`aria-current="page"`). A conversation outside the first 50 stays on that row. The sidebar batch is built once from the list after the row is added, and the row keeps its preview. `GET /my_messages` still shows only the first page. A guest who can open the conversation and cannot view its workspace still gets the plain panel.

### Upgrade notes

Bump to **0.38.1**. There is no Messages migration.

## [0.38.0] - 2026-11-19

A person who can open one conversation, and cannot view its workspace, gets a personal new-message notice they can see and open.

### Added

- `:message_received_personal` is a global notification. It is stored with no root, so it shows in that person's inbox and menu on every workspace. Messages registers it only when Notifications can accept a reply from someone who can view the conversation and not the workspace (`NotificationAuthorization.visible_for_reply?`, Notifications 0.21.1).
- On that Notifications release, fan-out asks Accessible once which recipients can `:view` the workspace root. People who can, and staff filed on `admin_notification_root`, keep `:message_received` exactly as in 0.36.0. Everyone else gets the personal notice.
- The personal notice uses the same thread and the same reply handler. Its link opens that conversation in My Messages (`GET /my_messages/:id`). When the person cannot view the workspace root, that screen omits host page nav, the people list, and host panel hooks. The row still names the mount parent.
- In-app is always available. Email is available too, and it is on by default only when an email channel is registered with Notifications. Otherwise the default is in-app.
- Opening the conversation marks both notice types read.

### Upgrade notes

Bump to **0.38.0**. There is no Messages migration. The gemspec still accepts Notifications `>= 0.18.0`. 0.37.0 already shipped the Recording Studio 7.8 and Flatpack 0.2 pin bump.

Guests have their own notification settings for **Your messages** (`:message_received_personal`). Changing `:message_received` does not change that type, and registering `:message_received` again does not remove its reply handler.

On Notifications older than 0.21.1, every recipient still gets `:message_received` under the workspace root, the same as 0.36.0. Email for the personal type turns on only after the host registers an email channel. Members and admin-root staff are unchanged.

## [0.37.0] - 2026-11-19

Development and dummy pins move to Recording Studio 7.8, Flatpack 0.2, and the current L0–L4 Recording Studio gems. Gemspec floors stay the same.

### Changed

- Root and dummy Gemfiles pin `recording_studio` `~> 7.8` (`v7.8.0`), `flat_pack` `~> 0.2` (`v0.2.0`), `recording_studio_accessible` `~> 0.58` (`v0.58.0`), `recording_studio_admin` `~> 2.20` (`v2.20.0`), `recording_studio_api` `~> 1.21` (`v1.21.2`), `recording_studio_attachable` `~> 0.34` (`v0.34.0`), `recording_studio_cache` `~> 0.8` (`v0.8.0`), `recording_studio_icons` `~> 0.5` (`v0.5.0`), `recording_studio_logs` `~> 0.9` (`v0.9.0`), `recording_studio_metrics` `~> 0.10` (`v0.10.0`), `recording_studio_moveable` `~> 6.1` (`v6.1.0`), `recording_studio_notifications` `~> 0.21` (`v0.21.1`), and `recording_studio_trashable` `~> 1.3` (`v1.3.0`).
- The dummy also pins `recording_studio_publishable` `~> 1.5` (`v1.5.0`) and `recording_studio_root_switchable` `~> 0.17` (`v0.17.0`).
- Users stays `v0.39.0`. Internationalization stays `v0.3.0`. Site Settings stays `v0.6.0`. Terms and Conditions stays `v0.22.0`. `view_component` stays `4.19.0`.
- Notifications stays on `v0.21.1`, the pin main already shipped in 0.36.0. This release does not move it back to `v0.21.0`.

### Upgrade notes

Hosts MUST run the Recording Studio 7.4, 7.5, and 7.7 migrations if they have not.

flat_pack 0.2.0 is supported; hosts moving to 0.2 must remove the manual `flat_pack/heroicons` importmap pin and any `flat-pack--icon` controller registration.

No Messages migration. Bump to **0.37.0**. Compare [v0.36.0...v0.37.0](https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.36.0...v0.37.0).

## [0.36.0] - 2026-11-19

A reply to a new-message notice is posted back into that conversation.

### Added

- Messages registers a reply handler for `:message_received` when Notifications provides `register_reply_handler`. The handler reads `metadata["message_group_id"]`, posts with `send_message` as the recipient, and returns `ReplyResult.ok`. A recipient without `:edit` is `rejected(:not_authorized)`. A missing or trashed conversation is `rejected(:group_missing)`. A blank body with no files is `rejected(:empty)`.
- `:message_received` lists `:email` in `available_channels`. `default_channels` stays `[:in_app]`. A host that registers the type first keeps its own channels. The reply handler still registers.
- Each `:message_received` notice stores `thread_key` as the conversation id when `Notify` accepts `thread_key:`.
- A notice filed on the conversation root also stores that conversation as `recording` when `Notify` accepts `recording:`. The root stays the workspace root. Staff filed on `admin_notification_root` stay there, and those copies still omit `recording`.
- Notices for a send run after that write commits. A rolled-back reply does not notify anyone.

### Upgrade notes

Bump to **0.36.0**. The Messages gemspec still accepts Notifications `>= 0.18.0`. There is no Messages migration.

To turn on inbound replies:

1. Pin Notifications `v0.20.0` or newer. Run `bin/rails generate recording_studio_notifications:migrations`, then `bin/rails db:migrate`. Notifications `0.21.0` and `0.21.1` add no migration of their own.
2. Opt `:message_received` into `:email` for the people who should get mail. The default stays in-app.
3. Inbound mail is handled outside this gem. Messages posts the body and file blobs it is given.

A guest who can view the conversation, and not the workspace root, can reply when Notifications is `0.21.1` or newer. On an older Notifications, a reply works for anyone who can view the root the notice is filed on. On Notifications older than 0.20.0, Messages does not register a reply handler and does not pass `thread_key:`. Sending stays as it was in 0.35.0.

## [0.35.0] - 2026-11-19

Public contact can pass a signup source through to Recording Studio Users.

### Added

- `public_contact_form`, `public_contact_modal`, and `begin_public_contact` take optional `source:`. It is a flat hash. Messages signs it into `source_token` (own purpose, 24-hour expiry, bound to the mount). The form, the modal URL, and restart keep that token.
- A new address that signs up through public contact passes the hash to `start_otp_challenge!` when that method accepts `source:`. `complete_public_contact` and the return POST pass `session:` into `complete_email_proof!` when that method accepts `session:`. On Users 0.39.0, `registration.completed.recording_studio_user` then includes `source:` for `method: :otp`, and `after_registration` hooks that declare `source:` receive it.
- Omit `source:` and the request matches 0.34.0. On Users 0.39.0 a new signup still emits `registration.completed` with `method: :otp` and no `source` key. An older Users keeps the 0.34.0 calls, with neither keyword.

### Changed

- On Users 0.36 and newer, the code step has no terms checkbox. Consent belongs on `signup_notice_partials` and `after_registration`. This gem does not record that acceptance. An older Users keeps its own code step.
- On Users that share one account cooldown between send and resend, a resend in that window waits. An older Users keeps its own resend timing.

### Upgrade notes

No migration. Bump to **0.35.0**. Users stays out of the gemspec. The development Gemfile pins Recording Studio `v7.3.0`, API `v1.2.1`, and Attachable `v0.31.0` so Users 0.39.0 resolves. The gemspec floors are unchanged.

Users **0.39.0** is needed only to get the signup source and the `registration.completed` event. Public contact keeps working on an older Users. Messages passes `source:` and `session:` only when the loaded Users method accepts that keyword. A method that forwards with `...` is treated as 0.39.0 or newer when that is the loaded gem version. Hosts already on Users 0.39 have the sign-in lock and sign-in link tables from Users 0.34 and 0.35. The dummy app copies those tables so it boots on that pin. This gem adds no table of its own.

The code step no longer includes the terms checkbox from 0.24.1. Put signup consent on Users `signup_notice_partials` and record acceptance from `after_registration` if the host still needs it. A resend inside `otp_resend_cooldown` (60 seconds by default) now waits, because Users counts the send and the resend on one account cooldown.

Pass `source:` from the helper or from `begin_public_contact`. Messages does not read the hash. Users checks the keys and values when the code is sent. A tampered token, an expired token, or a token minted for another mount is rejected. No conversation is written. A signed-in person and an existing confirmed account do not send the source.

Hosts that call `complete_public_contact` themselves should pass the same `session:` the code was issued with.

```erb
<%= public_contact_form(mount, source: { campaign: "spring" }) %>
```

```ruby
RecordingStudioMessages.begin_public_contact(
  mount_recording: mount,
  name: "Ada Lovelace",
  email: "ada@example.com",
  body: "The quieter crop is in.",
  current_actor: nil,
  request: request,
  session: session,
  source: { campaign: "spring" }
)
```

## [0.34.0] - 2026-11-19

Hosts can place an inbox card for each conversation source.

### Added

- `messages_inbox_card(title:, actor: nil, mine: false, mount: nil, limit: 3)` and `RecordingStudioMessages::InboxCard.new` with the same keywords.
- `mine: true` lists direct grants through `my_group_recordings`. `mount:` lists one message center through `viewable_group_recordings`.
- The card shows the host title, an unread badge, the latest conversations, and a link to that inbox. A source with no viewable conversations renders nothing.
- When Recording Studio Dashboard is loaded, Messages registers a `:messages_inbox` widget with `empty: :hide`. Messages does not depend on that gem.

### Upgrade notes

No migration. Bump to **0.34.0**. Existing routes, list methods, and delivery behavior stay as they are. Restart the app after Recording Studio Dashboard is loaded so `:messages_inbox` registers. Messages does not depend on that gem.

Render one card per source. `mine: true` means direct grants. On a mount using `access: :members`, team members also hold direct grants, so the same thread can appear in both a `mine` card and that mount's card. Hosts that want a clean split use `access: :inherited` on the shared inbox mount.

```ruby
messages_inbox_card(title: "My messages", actor: current_actor, mine: true)
messages_inbox_card(title: "Team inbox", actor: current_actor, mount: mount)
```

With Dashboard, register a first row and pass the actor as the dashboard context, or an object that responds to `actor`. `title` and `mount` may each be a Proc that receives that context.

```ruby
row :inboxes, empty: :hide do
  widget :messages_inbox, id: :mine, span: 6, config: { title: "My messages", mine: true }
  widget :messages_inbox, id: :team, span: 6, config: {
    title: ->(context) { context.team_mount.parent_recording.recordable.name },
    mount: ->(context) { context.team_mount }
  }
end
```

## [0.33.2] - 2026-11-18

Message API `created_at` is a UTC ISO 8601 string.

### Fixed

- `RecordingStudioMessages::Api::Target.base_payload` sends `created_at` as UTC ISO 8601, for example `2026-11-18T05:27:09Z`. List, read, send, create, rename, and mark read use that payload.

### Upgrade notes

No migration. Bump to **0.33.2**. Clients that parsed `YYYY-MM-DD HH:MM:SS UTC` should parse ISO 8601. The string has no fractional seconds, matching `RecordingStudioApi::Serializers::RecordingSerializer`.

## [0.33.1] - 2026-11-18

Press center tools share the Message Center group again. Mark read and unread count name the conversation.

### Fixed

- The `:press_center` preset uses the OpenAPI tag `Message Center`. `mark_read` is titled Mark conversation read. `unread_count` is titled Count unread conversations.
- A placement with no preset and no `tags:` uses `Message Center`.

### Upgrade notes

None. Bump to **0.33.1**. No Messages migration. Tool names, inputs, routes, and access checks are unchanged.

## [0.33.0] - 2026-11-18

The message API is opt-in. A host places each surface, and Messages keeps the handlers.

### Changed

- The engine no longer calls `RecordingStudioMessages::Api.register!`. A configured API gets no message endpoints until the host places them.
- `RecordingStudioMessages::Api.place(api:, at:, mount:, preset: nil, actions: nil, names: {}, descriptions: {}, tags: nil)` registers one surface. `at` is the path segment. `mount` is a proc or message-center key for one mount, or `{ recordable_type:, key: }` when the path `:id` is the parent and the handler loads that parent's message center.
- Presets `:support` and `:press_center` choose the actions, default names, descriptions, and tags. The host can pass a smaller `actions` list and override names, descriptions, and tags.
- A conversation id is accepted only when that conversation sits on the placement's message center. Another center is not found.
- Unread count is for that message center. It uses the same list as `viewable_group_recordings` (`recordings_for`), so access inherited on that center is counted.
- Unknown actions, reserved MCP tree names (`list`, `show`, `create`, `update`, `delete`, `capability_action`, `describe`), and name or verb-and-path collisions raise `RecordingStudioApi::ConfigurationError` at boot.
- `at` cannot be a recordable resource name. The API will not dispatch a placed endpoint whose first segment is a resource.
- The first `place` on an API registers `Message`, `MessageGroup`, and `MessageMount` there as show-only. Create, update, and destroy stay off. A later `place` on that API leaves the registration as it is.

### Upgrade notes

- Bump to **0.33.0**. No Messages migration.
- Delete clients of `conversations/:id/...`, `message_centers/:id/...`, `unread_count`, and the `messages_*` tool names. Those routes are gone.
- `at` is one path segment, and it cannot be a recordable resource name such as `mailboxes` or `messages`. The parent id still rides on `:id`, and `recordable_type` says which recording that id is.
- Place each surface. A support singleton and a press center look like this:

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

- On a parent placement the conversation id is the `conversation_id` input. The path `:id` is the parent. A singleton placement puts the conversation id in the path.
- Unread count is no longer the direct-grant total. It counts the placement's message center, including inherited access when the conversation list does.

## [0.32.2] - 2026-11-17

The seven message tools share a Message Center group. Each title is a short action.

### Changed

- `messages_create_group`, `messages_list_conversations`, `messages_mark_read`, `messages_read_thread`, `messages_rename_group`, `messages_send_message`, and `messages_unread_count` use the OpenAPI tag `Message Center`.
- Titles are Start conversation, List conversations, Mark conversation read, Read messages, Rename conversation, Send message, and Count unread conversations.
- The read-thread description keeps the word thread.

### Upgrade notes

None. Bump to **0.32.2**. No Messages migration. Tool names, inputs, routes, and access checks are unchanged.

## [0.32.1] - 2026-11-17

The seven message tools say what they do, where each id comes from, and which fields come back.

### Changed

- `messages_list_conversations`, `messages_create_group`, `messages_unread_count`, `messages_send_message`, `messages_read_thread`, `messages_rename_group`, and `messages_mark_read` descriptions name the message center, the conversation id, each input, and the returned fields.
- The path parameter `id` is documented, so it no longer falls back to "Path parameter id."

### Upgrade notes

None. Bump to **0.32.1**. No Messages migration. Tool names, inputs, routes, and access checks are unchanged.

## [0.32.0] - 2026-11-17

The public name is message center. API paths, the split partial, the panel frame, and the dummy staff route use that name.

### Changed

- List is `GET message_centers/:id/conversations`. Create is `POST message_centers/:id/create_group`. There is no alias. `recordable_type` stays `RecordingStudioMessages::MessageMount`. List stays `:view`. Create stays `:edit`. Endpoint names stay `messages_list_conversations` and `messages_create_group`.
- List and create descriptions, and the `after_id` error, say message center.
- The split partial is `message_groups/message_center`. The height local is `message_center_height_class`. The turbo frame id is `messages-message-center-panel`.
- The dummy staff route is `/staff/message_center`.

### Upgrade notes

- Bump to **0.32.0**. No Messages migration.
- API paths renamed from desks/ to message_centers/; clients must update.
- Render `message_groups/message_center` and pass `message_center_height_class`. The panel frame helper is `messages_message_center_panel_id`.
- Point staff links at `/staff/message_center`.

## [0.31.0] - 2026-11-16

Registered message endpoints declare a recordable type and a required role so they load on Recording Studio API 0.26. Conversation and message center handlers read the recording API already resolved.

### Changed

- `conversations/:id/*` registers `recordable_type` `RecordingStudioMessages::MessageGroup`. `message_centers/:id/*` registers `recordable_type` `RecordingStudioMessages::MessageMount`. `unread_count` has no `:id` and stays unscoped.
- Every catalog endpoint passes its `required_role`. `messages_mark_read` is POST and stays `:view`. List, read, and unread count stay `:view`. Send, create, and rename stay `:edit`.
- The six `:id` handlers use `context.recording`. Recording Studio API loads that recording and authorizes `required_role` before the handler. `unread_count` still authorizes `:view` on the access recording. List still checks `after_id` in the handler.
- Development and the dummy pin Recording Studio API tag `v0.26.0`. The gemspec does not depend on `recording_studio_api`. Other addon dependencies use an upper cap, and Attachable already depends on API.

### Upgrade notes

- Bump to **0.31.0**. No Messages migration.
- Hosts on Recording Studio API older than `0.26.0` must bump. Pin tag `v0.26.0`. API `1.0` needs Recording Studio `>= 7.1`, so a host on core 7.0 stays on `0.26.0`.
- A `:id` that is the wrong recordable type, outside the token, or trashed is 404 before the handler runs.
- Notifications through `0.19` and Users through `0.31` still register `:id` endpoints without `recordable_type`. Loading those tags with API `0.26` raises `ConfigurationError` at boot. The dummy opts those callers out until those gems declare a type.

## [0.30.2] - 2026-11-16

Generic Message create and destroy are refused. Notices filed on another root omit the line. Send `return_to` rejects a protocol-relative path.

### Security

- `Message` is registered with Recording Studio API as show only (`operations: %i[show]`, `auto_capability_actions: false`, no capability actions). `POST /recording_studio_api/api/v1/messages` and `DELETE /recording_studio_api/api/v1/messages/:id` return `unsupported_action`. `GET /recording_studio_api/api/v1/messages/:id` still returns the line to an actor who can view it. Send still goes through `send_message`.
- A `:message_received` notice whose root is not the conversation root omits the message text. The title stays the conversation name. A notice filed on the conversation root still includes the truncated line and the message recording.
- Send `return_to` is accepted only when it starts with a single `/` that is not followed by `/` or `\`.

### Upgrade notes

- Bump to **0.30.2**. No Messages migration.
- Hosts with API clients that create or destroy a message through the generic resource endpoints will now be refused. Use `conversations/:id/send_message`. Show still works.
- Staff notices filed under `admin_notification_root` no longer include the message text.
- A send `return_to` that starts with `/\` is ignored. The response goes back to the conversation.

## [0.30.1] - 2026-11-15

The dummy pins Terms `v0.20.0`. That release accepts Moveable 5, so the dummy no longer rewrites the Terms gemspec.

### Changed

- The dummy pins `recording_studio_terms_and_conditions` at tag `v0.20.0`. The checkout of `v0.19.1` and the Moveable cap rewrite are gone.

### Upgrade notes

- Bump to **0.30.1**. No Messages migration.
- Hosts that pin Terms can use tag `v0.20.0`. It allows Recording Studio 7 and Moveable `>= 5.0.0, < 6.0` without a local gemspec edit.

## [0.30.0] - 2026-11-15

Requires Recording Studio 7. Roots are created with `create_root_recording!`. `root_recording_for` only finds an existing root.

### Changed

- Gemspec requires `recording_studio >= 7.0, < 8.0`, `recording_studio_accessible >= 0.44.0, < 1.0`, `recording_studio_attachable >= 0.28.0, < 1.0`, `recording_studio_metrics >= 0.9.0, < 1.0`, and `recording_studio_notifications >= 0.18.0, < 1`.
- Development and the dummy pin Recording Studio `v7.0.0`. Companion pins that reject core 7 move to Accessible `v0.44.0`, Attachable `v0.28.0`, API `v0.24.0`, Publishable `v0.18.1`, Trashable `v0.17.0`, Root Switchable `v0.16.0`, Moveable `v5.0.0`, Notifications `v0.18.0`, Admin `v2.16.0`, Metrics `v0.9.0`, Logs `v0.8.0`, Users `v0.30.0`, Internationalization `v0.3.0`, and Terms `v0.19.1`. Flatpack is `v0.1.376` because Attachable 0.28 requires it. Cache, Icons, and Site Settings stay. Terms `v0.19.1` still requires Moveable `< 5`, so the dummy checks out that tag and opens the cap to `>= 5.0.0, < 6.0`. Puma is `8.1.0`. The dummy pins `msgpack >= 1.8.7`.
- Seeds and tests that created a root with `root_recording_for` call `create_root_recording!(recordable, actor:)`. Lookups stay on `root_recording_for`.
- The dummy sets `config.authorize_write` so a present actor may write, including a new root. It does not set `allow_unauthorized_writes`.
- Kept queries stay on `Recording.kept` and `RecordingStudio.kept_sql`. The dummy no longer defines `recording_studio_trashable_kept_sql`. API 0.24 uses the core helpers. Trashable 0.17 does not provide that method.

### Upgrade notes

- Bump to **0.30.0**. No Messages migration.
- Install Recording Studio `>= 7.0, < 8.0` (tag `v7.0.0`). Copy core migration `20261114090000_add_root_recording_id_to_recording_studio_events` if `recording_studio_events.root_recording_id` is missing.
- Pin Accessible `>= 0.44.0, < 1.0` (tag `v0.44.0`), Attachable `>= 0.28.0, < 1.0` (tag `v0.28.0`), Metrics `>= 0.9.0, < 1.0` (tag `v0.9.0`), and Notifications `>= 0.18.0, < 1` (tag `v0.18.0`). Attachable 0.28 needs API `v0.24.0`, Moveable `v5.0.0`, and Flatpack `v0.1.376`. Accessible 0.44 needs Trashable `>= 0.17.0`.
- Replace `root_recording_for` calls that created a root with `create_root_recording!(recordable, actor:)`. Leave lookups on `root_recording_for` and handle `nil`.
- Set `config.authorize_write` and pass an actor on writes. A new root is authorized with `root_recording` nil. Do not set `allow_unauthorized_writes`.
- Users `v0.30.0` defaults `minimum_password_length` to 12. The dummy sets it to 6 so the demo password stays `Password`.

## [0.29.0] - 2026-11-14

A host `config.authorize_write` that rejects a Message or MessageGroup write raises `RecordingStudio::AuthorizationError`. The write services turn that into `RecordingStudioMessages::NotAuthorized` so existing callers keep their denial.

### Changed

- `trusted_write` rescues `RecordingStudio::AuthorizationError` around the block `CreateGroup`, `SendMessagePersist`, and `RenameGroup` already use, and raises `RecordingStudioMessages::NotAuthorized`. Create uses "You can't start a message here." Send uses "You cannot send to this conversation." Rename uses "You cannot open this conversation."
- Rename answers that denial with the same empty forbidden response it uses when the person cannot edit. Public contact already rescues `RecordingStudioMessages::Error` (`NotAuthorized` is a subclass) and shows "You cannot send this message." The API already maps `NotAuthorized` to `RecordingStudioApi::AuthorizationError`.

### Upgrade notes

- Bump to **0.29.0**. No Messages migration.
- Hosts do not rescue `RecordingStudio::AuthorizationError` from these services. Rescue `RecordingStudioMessages::NotAuthorized`, or the existing `Error` handler, and keep the denial you already show.

## [0.28.0] - 2026-11-14

Kept conversations, messages, grants, and tags go through `RecordingStudio::Recording.kept` and `RecordingStudio.kept_sql`. This gem no longer reads `trashed_at` or calls Trashable SQL helpers.

### Changed

- Inbox, thread, unread, tag, reference, and metrics queries use `Recording.kept`. Join SQL uses `RecordingStudio.kept_sql` with the table alias.
- `unread_ids_among` skips trashed conversations.
- Gemspec requires `recording_studio >= 6.14.0`. Development and the dummy pin tag `v6.14.0`. The dummy copies core's `root_recording_id` events migration.
- Development and the dummy pin Accessible `v0.42.0`. The gemspec floor is `recording_studio_accessible >= 0.42.0, < 1.0`.
- Trashable stays a development pin at `v0.16.0` and is not a gemspec dependency. Trashable registers the `:trashable` recording filter. The dummy does not. The dummy defines `recording_studio_trashable_kept_sql` as `RecordingStudio.kept_sql` because API `0.23` still calls that method.

### Upgrade notes

- Bump to **0.28.0**. No Messages migration.
- Pin Recording Studio `v6.14.0` (`>= 6.14.0`). Copy core migration `20261114090000_add_root_recording_id_to_recording_studio_events` if the host has not already.
- Pin Accessible `v0.42.0` (`>= 0.42.0, < 1.0`). Accessible 0.42 needs Trashable `>= 0.16.0`.
- Pin Trashable `v0.16.0`. That release registers the kept filter. Drop a host copy of the same `:trashable` filter. With no filter registered, `kept` still matches every recording.

## [0.27.0] - 2026-11-14

Host write policies can tell a gem Message or MessageGroup write from any other write. `RecordingStudioMessages.trusted_write_context` is set only around those writes.

### Added

- `RecordingStudioMessages.trusted_write_context` returns nil, or a frozen value with `action` (`:create_group`, `:send_message`, or `:rename_group`) and `mount_recording`.
- `RecordingStudioMessages.trusted_write(action:, mount_recording:) { ... }` sets that marker for the block and restores the previous value afterwards, including when the block raises. Services call it. Hosts read the context.
- `Services::CreateGroup` sets `:create_group` around `RecordingStudio.record!`. `Services::SendMessagePersist` sets `:send_message` around `RecordingStudio.record!` and around the conversation `last_message_at` update. `Services::RenameGroup` sets `:rename_group` around `root.revise`, after the existing `:edit` check. `EnsureMount` does not set it.

### Upgrade notes

- Bump to **0.27.0**. No Messages migration.
- To allow Message and MessageGroup writes only from this gem, read `trusted_write_context` in `config.authorize_write`. A nil context means the write did not come from these services. Returning false for `:rename_group` keeps rename closed while create and send stay open. See the README.

## [0.26.0] - 2026-11-13

`send_message` on an `:inherited` mount notifies everyone with effective access of at least `:view`. `:members` mounts still notify direct grants only. Inherited people still get no grant.

### Changed

- `Services::NotifyGrantedActors` on an `:inherited` conversation calls `RecordingStudioAccessible.actors_with_access(recording:, minimum_role: :view)` and drops the sender. Actors are deduped. `:members` still uses `RecordingStudioMessages.granted_actors`. An explicit `recipients:` list still replaces that set.
- Development and the dummy pin Accessible `v0.33.0`. The gemspec floor is `recording_studio_accessible >= 0.33.0, < 1.0`.

### Upgrade notes

- Bump to **0.26.0**. No Messages migration.
- Pin Accessible `v0.33.0` (`>= 0.33.0, < 1.0`). `actors_with_access` is not in 0.32.
- Hosts on `:inherited` mounts will notify people who only inherit from the mount or root. They still receive no direct grant, and `/my_messages` still lists direct grants only. `:members` message centers are unchanged. Notification settings still decide delivery.

## [0.25.1] - 2026-11-13

Open the Accessible and Attachable gemspec ranges so the latest family tags resolve, and pin development and the dummy to those tags.

### Changed

- Gemspec `recording_studio_accessible` is `>= 0.24.0, < 1.0` (was `~> 0.24`). Gemspec `recording_studio_attachable` is `>= 0.13.0, < 1.0` (was `~> 0.13`). `recording_studio` stays `>= 6.1.0`. `flat_pack` stays `>= 0.1.349`.
- Development and the dummy pin Flatpack `v0.1.357`, Recording Studio `v6.7.0`, Accessible `v0.32.0`, Admin `v2.13.0`, API `v0.23.0`, Attachable `v0.23.0`, Cache `v0.6.3`, Icons `v0.2.1`, Logs `v0.7.4`, Metrics `v0.8.0`, Moveable `v4.1.1`, Notifications `v0.15.0`, and Trashable `v0.14.0`. Users stays `v0.28.1`. The dummy also pins Publishable `v0.15.0`, Root Switchable `v0.15.0`, Site Settings `v0.5.6`, Terms and Conditions `v0.18.0`, and Internationalization `v0.2.2`.
- Attachable `v0.23.0` depends on Recording Studio API, so the root Gemfile pins API, Moveable, Icons, and Redis next to the other git gems.
- The dummy sets `config.allow_unauthorized_writes = true` because Recording Studio 6.5 refuses writes that have no authorizer. The switcher layout is `nil` (Root Switchable 0.15 removed `recording_studio_root_switchable/blank`). The switch page requires Accessible `:view` on the current root. Terms registers `Section` and `Clause`. Dummy migrations add Trashable `purge_at` and the Terms outline tables.

### Removed

- `test/support/widen_recording_studio_requirement.rb`. The pinned tags allow Recording Studio 6.x, so Bundler no longer rewrites their gemspecs.

### Upgrade notes

- Bump to **0.25.1**. No Messages migration.
- Hosts that install Accessible `0.32` or Attachable `0.23` need these open ranges. `~> 0.24` and `~> 0.13` will not resolve those tags.
- Attachable `0.23` needs Recording Studio API `~> 0.23` in the host Gemfile (git tag `v0.23.0`), plus Moveable, Icons, and Redis, because those gems are not on RubyGems.
- Recording Studio `6.5` fails closed. Set `config.authorize_write` or `config.allow_unauthorized_writes = true` before `record!`.
- Hosts on Trashable `0.14` run `bin/rails generate recording_studio_trashable:migrations` and migrate, then `bin/rails recording_studio_trashable:restamp_purge_at` once.
- Hosts on Terms `0.18` register `RecordingStudioTermsAndConditions::Section` and `Clause`, generate that gem's migrations, and run `recording_studio_terms_and_conditions:seed_outline`.
- Root Switchable `0.15` checks Accessible `:view` on the current root before the switch page. Drop `layout "recording_studio_root_switchable/blank"`.

## [0.25.0] - 2026-11-12

Send, list, read, and create on Recording Studio API, plus rename, mark read, and unread count. Handlers call `RecordingStudioMessages.send_message`, `.viewable_group_recordings`, `.message_recordings`, `.create_group`, `.rename_group`, `.mark_read`, and `.unread_count`. Generic Message create stays off. Public contact, ensure_mount, tags, composer, and membership lock stay off this surface.

### Added

- Scoped message endpoints on Recording Studio API (`messages_send_message`, `messages_read_thread`, `messages_rename_group`, `messages_mark_read`, `messages_create_group`, `messages_list_conversations`, `messages_unread_count`). `:messages` is not enabled on MessageGroup or MessageMount. A colliding type or endpoint name raises. `list_conversations` uses the HTML inbox page size (`MessageGroupsController::PAGE_SIZE`, 50), clamps `limit` to 1..that size, and returns `after_id` only when the page is full. Type APIs register with `capability_actions: []`. Handlers map `RecordingStudioMessages::Error` to 422. Create with a blank title and no recipients raises `RecordingStudioApi::InvalidActionInputError` at the handler. Tags are not accepted over the API. Other `ArgumentError` stays a 500.
- Dummy mounts Recording Studio API `v0.21.3` so hosts and MCP adapters can use the same Accessible-gated surface.

### Upgrade notes

- Bump to **0.25.0**. No Messages migration. This gem still has no gemspec dependency on Recording Studio API.
- Hosts that already have Recording Studio API get these actions when this gem loads. Install and mount API (and MCP, if you use it) as those gems document.
- Access matches the HTML screens: `:view` to list, read, mark read, and unread count; `:edit` to send, create, and rename. A conversation in another workspace is 404.
- `create_group` still grants Accessible membership through the existing helper. On a `:members` message center `CreateGroupPeople` requires `:admin`, so the API client must be an admin client.
- Unread count is the grant's Accessible scope, not every workspace that actor can see.

## [0.24.1] - 2026-11-12

Public contact follows Recording Studio Users 0.28.1. The modal finish POST uses the fresh CSRF token, a new address must tick live signup terms, and the return token is url-safe.

### Changed

- After an inline verify, the modal copies `csrf_token` from `recording_studio_user:signed_in` onto the finish POST. A token from before session rotation does not send the message. The code box is asked for an HTML response so Turbo swaps the frame and that script can run.
- A new address sees the Users terms checkbox in the modal when live signup terms are pending. Unticked, the code does not finish the account, sign the person in, or send the message. Ticked, Users records acceptance with source `checkbox` and the message sends. An existing account does not see the checkbox.
- The return token is url-safe. It still names one pending intent, lasts 15 minutes, and a second POST returns the same conversation.
- The modal code box heading is "Verify it's you". The dialog title stays hidden on that step.

### Upgrade notes

- Bump to **0.24.1**. No Messages migration. Users stays out of the gemspec. Pin `recording_studio_user`, `~> 0.28.1`, tag `v0.28.1`. No Users migration.
- Hosts that embed `public_contact_modal` get the checkbox and the refreshed token from this gem. The full page still uses Users' code screen.
- A return token issued before this bump will not finish. Those tokens expire within 15 minutes.

## [0.24.0] - 2026-11-12

Public contact uses Recording Studio Users 0.28.0 for the email code. This gem no longer draws its own code form, resend, or verify step. A person who enters the right code is signed in, including a new address that Users registers.

### Changed

- The full page redirects to Users' code screen. The modal draws `RecordingStudioUser::OtpCodeForm` inside the contact frame.
- Users does not call back. The return path carries a signed, purpose-scoped token that lasts 15 minutes. `GET /public_contact/return` does not send. `POST /public_contact/return` finishes the contact when the signed-in person is the address on the pending intent. A second post returns the same conversation.
- `public_contact_sign_in_after_verification` remains and does nothing. A verified code always signs the sender in.
- A new address needs Users OTP registration. An existing confirmed account needs Users OTP login. An unconfirmed password account is refused with "Confirm that email, then try again."
- When OTP registration is off, a new address is refused with "Public contact needs Recording Studio Users email codes." No account is created.

### Removed

- `RecordingStudioMessages::PublicContact.submit_code!` and `resend!`.
- `GET` and `POST /public_contact/verify`, and `POST /public_contact/resend`.

### Upgrade notes

- Bump to **0.24.0**. No Messages migration. Users stays out of the gemspec. Pin `recording_studio_user`, `~> 0.28.0`, in the host Gemfile.
- Turn on Users `otp_enabled`, `otp_login_enabled`, and `otp_registration_enabled`. New-address public contact cannot send a code unless OTP registration is on. Login must be on for an address that already has a confirmed account.
- `public_contact_sign_in_after_verification` is a deprecated no-op. Leave the setting or delete it. Verified senders are signed in either way. A wrong code still signs nobody in.
- Signed-out `begin_public_contact` requires `request:`. Signed-in calls can still pass `request: nil`.
- Stop posting to the old verify and resend routes. Stop calling `submit_code!` and `resend!`.
- An unconfirmed password address has to confirm through the host's normal confirmation before public contact will accept it. This gem will not confirm that account.
- The sent screen is unchanged. `public_contact_success_redirect_url` still replaces "View conversation" for every sender. With no redirect, a verified sender now sees "View conversation" because they are signed in.

## [0.23.0] - 2026-11-11

Hosts can let people start a conversation from a Messages mount and pick who it goes to. The feature stays off until the host declares `contacts:` on `Messages.to`. There is no migration.

### Added

- Optional `contacts:` callable on `RecordingStudio::Capabilities::Messages.to`. Messages calls it as `contacts.call(actor:, mount:, query:)`. A blank query is the allowlist. The New message button renders only when that callable is present and the actor has Accessible `:edit` on the mount.
- `create_group(..., recipients:, body:)`. Recipients are re-checked against the resolver. Each recipient gets a direct `:edit` grant. On `:members` the creator is still admin. On `:inherited` the creator gets a direct `:edit` grant only. The first message, grants, and tags commit together. Title is optional when recipients are present. Body is required.
- Gem routes to search contacts and create the conversation. The list header uses an icon New message control. The modal uses Flatpack Select (`multiple`, remote search) so chips live in the trigger, then submits with Send. When title is omitted, the stored name is the creator then the recipients in pick order. List rows, the panel header, and the page heading CSS-truncate that name with the full string in a title tooltip. `Sent` and seen faces sit under the viewer's own last line only. Received lines keep the hover timestamp and omit that status row. Seen faces omit that line's author. Read cursors and unread stay as they are.

### Upgrade notes

- Bump to **0.23.0**. No Messages migration.
- Declare `contacts:` on each mount type that should offer New message. Omit it to keep the button hidden and create-with-recipients rejected.
- Keep calling `create_group(mount, title:, actor:)` when you are not starting a conversation with people. Pass `recipients:` and `body:` only for that flow.

## [0.22.0] - 2026-11-11

Per-mount access mode on `Messages.to`. Shared message centers stay membership grants. Message centers under an owner root inherit Accessible from the tree. Existing grants are untouched. No migration.

### Added

- `access: :members` (default) or `access: :inherited` on `RecordingStudio::Capabilities::Messages.to`.
- `create_group(..., admin:)` on `:members` grants that actor `:admin` instead of the creator. `:inherited` writes the conversation and grants nobody.
- Public contact on `:inherited` grants the sender `:edit` only, treats `public_contact_recipient_resolver` as notification-only, and allows an empty resolver. "Nobody can receive this message." stays a `:members` failure.
- Dummy Site mailbox mount uses `access: :inherited`. Workspace `support` stays `:members`.

### Upgrade notes

- Bump to **0.22.0**. No Messages migration.
- Declare `access: :inherited` on mounts that sit under an owner root. Leave shared inboxes on `:members`.
- Direct grants you already wrote stay. New `:inherited` conversations do not mint staff grants. `/my_messages` still lists direct grants only.

## [0.21.0] - 2026-11-10

Composer + menu items and typed recording cards are host/gem registries. Message bodies auto-link `http` and `https` after HTML escape. Conversation message centers, unread, seen faces, and the v0.17–v0.19 slots stay as they are.

### Added

- `register_composer_action(key, label:, icon:, partial:, src:, title:, size:, if:)`. The + menu lists upload plus every registered item whose `if` returns true. Messages owns the Flatpack modal (id, title, close, size, default `:sm`). Pass exactly one of `partial:` (light body) or `src:` (lazy Turbo frame). Search and pickers should use `src:` with their own endpoint and Accessible checks. Insert with `messages:composer-insert` (`text` optional, `reference: { recording_id, title, url }`). That event closes the modal. A `reference` becomes a removable composer chip and submits as `references:`. It does not insert title or URL text.
- `register_message_embed(recordable_type, partial:)`. Unregistered types use Flatpack `Chat::LinkCard` as their own MessageGroup `messages` slot item below the bubble. Hidden, trashed, and missing targets still occupy a slot with no `href`, so the kit paints its muted Unavailable card. They never leak the unseen title.
- `send_message(..., references:)` writes `recording_studio_message_references` in the same commit. The sender needs Accessible `:view` on the target. The target must sit under the mount parent. A blank body is allowed when a reference or file is present.
- `preview_text(body, references:)` builds notice and inbox fallback copy from reference titles when the stored body is blank. Messages does not name other gems.
- Thread render loads one page of references in a batched query, then `recordings_for` per distinct parent.
- `http`/`https` auto-link with `rel="noopener noreferrer nofollow"` and `target=_blank`.

### Upgrade notes

- Bump to **0.21.0**.
- Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
- Pin Flatpack git tag `v0.1.349` and rebuild Tailwind. The gemspec floor is `flat_pack >= 0.1.349`.
- Pin `recording_studio_messages/controllers` in the host importmap.
- Register composer actions and embeds from the host or another gem. Defaults stay no-ops aside from auto-linking and LinkCard. Pass exactly one of `partial:` or `src:`. Search and pickers use `src:` and their own Accessible checks. Do not render `FlatPack::Modal` in the body. `messages:composer-insert` closes the Messages modal.

## [0.20.1] - 2026-11-10

The conversation list header no longer shows the mount parent name (or "My messages") by default. Unread controls, the host toolbar slot, and the open conversation header stay as they are.

### Changed

- The list `Chat::Header` title is blank unless a host overrides `messages_list_header_title(mount:, actor:)`. That hook defaults to nil. `messages_list_toolbar` is unchanged. Page titles and back tooltips still use `messages_inbox_title` / `inbox.my_title`.

### Upgrade notes

- Bump to **0.20.1**. No Messages migration on top of 0.20.0.
- Mount message centers and `/my_messages` drop the list-header name. Override `messages_list_header_title(mount:, actor:)` to put one back. Leave it undefined to keep the header as controls only.

## [0.20.0] - 2026-11-10

Bubble times stay in the DOM and show on hover, tap, or focus. A clock `Chat::DateDivider` sits between consecutive lines when the gap is more than 15 minutes, in addition to day breaks. Last-line status is `Chat::SentAt` until others have read it, then seen faces occupy the group `status` slot. The v0.17 header hooks, v0.18 rename, and v0.19 toolbar/unread stay as they are.

### Added

- `RecordingStudioMessages.configuration.time_break_after` defaults to 15 minutes. An integer is minutes. Dividers are computed from the already-loaded thread. There is no extra query.
- Last message `Chat::MessageGroup` `status` is `Chat::SentAt` (`Sent 2:30 PM`) when nobody else has caught up. With `read_receipts`, seen faces render in that slot instead of a second message row.

### Changed

- Development and dummy pin Flatpack `v0.1.347`. The gemspec floor is `flat_pack >= 0.1.347`.
- `SentMessage` / `ReceivedMessage` take `timestamp:` and `reveal_timestamp: true`. The time uses Flatpack's `fp-chat-timestamp` clip, not a visible `Text` meta row. `MessageMeta` still draws a sent check, so it stays out of the bubble.

### Upgrade notes

- Bump to **0.20.0**. No Messages migration on top of 0.19.0.
- Pin Flatpack git tag `v0.1.347`. Reload Flatpack CSS. The timestamp clip lives in kit CSS, so do not rebuild Tailwind for it. Rebuild only if the host is still on a Flatpack older than `v0.1.346` that lacked the bubble radius tokens.
- `pin_all_from` on Flatpack controllers loads `flat-pack--chat-timestamp-reveal`. If the host copied `build_stimulus.js`, register `ChatTimestampRevealController` as `flat-pack--chat-timestamp-reveal`.
- Set `config.time_break_after` when 15 minutes is the wrong gap.

## [0.19.0] - 2026-11-10

Unread filtering works on a mount inbox, and the list header is a host toolbar slot. The v0.17 panel header hooks and the v0.18 rename stay as they are.

### Added

- `viewable_group_recordings` / `ListGroups` take optional `unread: false`. Pass `true` to keep conversations whose `last_message_at` is after that actor's `last_read_at`, or that have a `last_message_at` and no read row. The filter runs after Accessible `recordings_for` and optional `tags:`. It uses the same `recording_studio_message_reads` cursors as `my_group_recordings(unread: true)` (`unread_ids_among`). Tags never grant access. Optional `after:` and `limit:` still page that filtered list.
- `MessageGroupsController` index and show read `params[:unread]` the same way `/my_messages` does. The Turbo panel stay as they are. Pagination and the unread toggle keep `unread` and drop `after_id`.
- Hosts can override `messages_list_toolbar(mount:, actor:)`. The default returns nil. The list header renders the built-in unread toggle first, then that host markup beside it, on the mount message center and on `/my_messages` (`mount:` is nil there). The hook grants no access.

### Upgrade notes

- Bump to **0.19.0**. No Messages migration on top of 0.18.0.
- Existing mount message centers show the unread toggle in the list header. Leave `messages_list_toolbar` undefined if that slot should stay empty beside the toggle.
- Pass `unread: true` to `viewable_group_recordings` when a host list should match the mount toggle.

## [0.18.0] - 2026-11-10

People with edit access can rename an open conversation in place. The list row title follows without remounting the message center.

### Added

- Click the conversation name in the open panel header to rename it. Flatpack `InlineEdit` saves on blur and Enter. The name is `MessageGroup#title`. Save goes through `RecordingStudioMessages.rename_group`, which revises that snapshot and writes an `updated` event. There is no new table.
- `PATCH /recording_studio_messages/message_groups/:id/rename` is the mount-scoped rename. The conversation must sit under a `MessageMount`. Optional `mount_id` must match that parent. Accessible `:edit` (and stronger roles) can hit it. `:view` sees today's plain title and gets 403. No access is 404. Tags never grant access.
- A successful save Turbo-updates `messages-inbox-title-<id>` on that list row. It does not replace the list. Blank names and names over 120 characters keep the old title and return 422 so InlineEdit can show its error state.

### Upgrade notes

- Bump to **0.18.0**. No Messages migration on top of 0.17.1.
- Raise `flat_pack` to `>= 0.1.346` so `InlineEdit` is present. Hosts already on 0.17.1's `v0.1.346` pin need no further Flatpack bump.
- Pin `flat_pack/copy` in the host importmap. `InlineEdit` imports it, and a missing pin leaves the title unclickable.
- People with Accessible `:edit` or stronger see the editable name. Everyone else still sees a plain title.

## [0.17.1] - 2026-11-10

Chat bubbles on the rounded theme pick up Flatpack's message radius and padding tokens. Default theme values stay as they were.

### Changed

- Development and dummy pin Flatpack `v0.1.346`. The gemspec floor stays `flat_pack >= 0.1.331`. Rounded `--chat-message-radius` is 18px. `--chat-message-padding-x` is 14px. `--chat-message-padding-y` is 10px.

### Upgrade notes

- Bump to **0.17.1**. No Messages migration on top of 0.17.0.
- Pin Flatpack git tag `v0.1.346`. Rebuild host Tailwind so `rounded-[var(--chat-message-radius)]`, `px-[var(--chat-message-padding-x)]`, and `py-[var(--chat-message-padding-y)]` exist.

## [0.17.0] - 2026-11-10

Hosts can put their own controls in the open conversation header. Messages still does not know about tickets.

### Added

- Hosts can override `messages_panel_right_header(group_recording, actor:, mount:)`, `messages_panel_right_header_mobile(group_recording, actor:, mount:)`, and `messages_panel_after(group_recording, actor:, mount:)`. Each default returns nil. The panel fills Flatpack `Chat::Panel` `right_header` and `right_header_mobile` only when that hook returns content, and renders `messages_panel_after` once after the panel inside the message center turbo frame. A blank return leaves the panel markup unchanged. `mount` is the conversation's parent `MessageMount` recording. The hooks grant no access. The host must run its own Accessible check.
- Filled right-header slots wrap host markup in `flex items-center gap-2 whitespace-nowrap p-4`. That is the inset Flatpack documents around `Chat::Panel` actions and the same `p-4` as `Chat::Header`. Flatpack 0.1.341's right-header parts have no padding of their own, so the wrap lives in Messages.

### Upgrade notes

- Bump to **0.17.0**. No Messages migration on top of 0.16.0.
- Existing message centers stay the same until a host defines one of those helpers.
- Return html-safe markup. Branch on `mount.recordable.key` when the host has more than one mount.

## [0.16.0] - 2026-11-10

A conversation can show who has caught up to the latest line when the host turns that on. The fake sent check is gone.

### Changed

- Message bubbles keep the time and no longer pass `state: :sent` into Flatpack `Chat::MessageMeta`. Flatpack has no "no status" state, so the time is `FlatPack::Text` in the meta slot.

### Added

- `RecordingStudioMessages.configure { |c| c.read_receipts = true }`. Default is `false`. Read cursors stay private until the host opts in.
- `seen_by(group_recording:, viewer:)` returns the actors whose cursor has reached the latest message. It uses `recording_studio_message_reads`, keeps people who currently have a ranked Accessible grant on that conversation, and drops the viewer. One batched lookup per conversation render. No new table.
- When the setting is on, those people show as small `Avatar`s under the latest line only. Earlier lines have none. Faces sit in a `Cluster` (no overlap) in the same column as the bubble, right for outgoing and left for incoming. At most three faces, then a `+N` avatar. Names go in the group label and tooltip. Faces update on the next render. Opening a conversation does not broadcast seen faces to other open windows.

### Upgrade notes

- Bump to **0.16.0**. No Messages migration on top of 0.15.0.
- Leave the setting off if you want the same private unread cursors as 0.15.0, minus the check mark.
- Set `config.read_receipts = true` to show seen faces under the latest line. Call `seen_by` if you render your own thread.

## [0.15.0] - 2026-11-09

Each person gets a private read cursor per conversation. Sending and conversation shape stay the same.

### Added

- Table `recording_studio_message_reads`: one row per actor per conversation (`last_read_at`, optional `last_read_message_recording_id`). Unique on `(actor_type, actor_id, message_group_recording_id)`. Indexed on `message_group_recording_id`. This is a fact table, not a recording.
- `mark_read(group_recording:, actor:)`, `unread?(group_recording:, actor:)`, and `unread_count(actor:)`. Unread means `last_message_at` is after `last_read_at`, or there is no read row and the conversation has a `last_message_at`. `unread_count` is the number of unread conversations in `my_group_recordings`, in one join.
- `my_group_recordings(..., unread: false)` can keep only unread conversations. `after:` and `limit:` still keyset-page that list.
- `send_message` upserts the sender's cursor so a line you sent is never unread for you.
- `MyMessagesController#show` and `MessageGroupsController#show` mark the conversation read after Accessible `:view`. Index auto-select does not. Marking read also sets `read_at` on that actor's unread `:message_received` notices for that conversation. The Notifications gem is unchanged. Bell clear-all does not touch read cursors.
- Inbox rows mark unread with a Flatpack avatar status dot, not a count. `/my_messages` has one round `bell-alert` button that toggles unread-only. `unread_count(actor:)` is the nav badge number. Other people's read state is never shown.
- An explicit `/my_messages/:id` Turbo visit marks the conversation read, then updates that row's unread avatar and `messages-unread-badge`. It does not replace the inbox list, so an unread-filtered row stays until the filter changes or the page reloads.

### Upgrade notes

- Bump to **0.15.0**. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
- Existing conversations start as read. The migration batches over the same direct ranked grants as `my_group_recordings` and inserts `last_read_at = last_message_at`.
- Keep calling `my_group_recordings(actor:)` as you do today. Pass `unread: true` when you want only unread rows. Call `unread_count(actor:)` for a badge.
- Do not treat a read row as access. Accessible grants still decide who can open a conversation.

## [0.14.0] - 2026-11-09

The public contact popup can carry generic conversation tags without exposing recording ids in the clear.

### Added

- `public_contact_form`, `public_contact_modal`, and `public_contact_modal_src` take optional `tags:` (a hash of a host key to a `RecordingStudio::Recording`). The helpers encode that hash as a signed, expiring `tag_token` query param and hidden field. Restart keeps the token. Omit `tags:` and the form matches 0.12.0.
- The public contact controller verifies `tag_token` with Rails `MessageVerifier` (purpose plus expiry). A tampered or expired token is rejected with "We couldn't send that message. Start a new one." No conversation is written. The response is 422, not 500.
- Verified tags must be live (kept) and inside the subtree of the mount's parent recording. The check uses batched `parent_recording_id` lookups, not recursive SQL. It reuses `MessageGroupTags.normalize_tags` / `tags_from_ids` from 0.12.0. Tags never grant access.
- `PublicContact.begin(tags:)` still receives the hash on both the signed-in path and the email-code path.

### Upgrade notes

- Bump to **0.14.0**. No Messages migration on top of 0.13.0.
- Pass `tags:` into `public_contact_form` or `public_contact_modal` when the host already knows the recordings. Keep calling `begin_public_contact(tags:)` from host Ruby when you are not using the popup helpers.
- Keys stay host vocabulary. This gem still does not know kits.

## [0.13.0] - 2026-11-09

An actor can open one inbox of conversations they were added to, across every message mount. The mount message center stays as it is.

### Added

- `my_group_recordings(actor:, after: nil, limit: nil)`. Returns a relation of kept `MessageGroup` recordings that have a kept, effective direct Accessible grant for that actor. Inherited access on a root or mount does not add a row. The relation orders by `last_message_at` (newest first), then recording id. Pass `limit:` and `after:` (a recording from the previous page) for keyset pages.
- `GET /my_messages` and `GET /my_messages/:id`. The split message center reuses `Chat::InboxRow`. Each row shows the mount parent name. Opening a conversation keeps this inbox in the sidebar. Back returns here. Conversation `#show` on a mount is unchanged.
- `recording_studio_message_groups.last_message_at` (nullable datetime, indexed). `send_message` writes it. The install migration backfills it from each conversation's newest kept message.

### Fixed

- `my_group_recordings` only counts ranked Accessible roles (`view`, `edit`, `admin`). Unranked direct grants and unranked `depends_on` managers stay out of My messages, so index no longer authorizes a grant that `#show` would deny.
- `GET /my_messages/:id` in a turbo frame authorizes the conversation and skips the inbox query.
- `after_id` is ignored unless it is a MessageGroup in that actor's inbox.
- My messages loads latest messages, grant actors, and row readiness once per page.

### Upgrade notes

- Bump to **0.13.0**. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
- Mount the engine as you already do. Then link to `my_messages_path` (or `recording_studio_messages.my_messages_path` from the host).
- Keep `viewable_group_recordings` and `ListGroups` for a single mount message center. Do not point those callers at `my_group_recordings`.
- Unread stays a placeholder (`unread_count: 0`).

## [0.12.0] - 2026-11-09

A conversation can take its tags in the same commit that creates it. Hosts can count those conversations without an actor. Public contact can store the same tags on a pending intent.

### Added

- `create_group(mount_recording, title:, actor:, tags: nil)`. `tags:` is a hash of a host key to a `RecordingStudio::Recording`. `nil` and `{}` write no tag rows. The conversation, the owner grant, and the tag rows commit together. A failed owner grant rolls all three back.
- `tagged_group_recordings(mount_recording:, tags:)`. Returns an unsorted relation of kept `MessageGroup` children of that mount. It does not take an actor and it does not call Accessible. Empty `tags` adds no filter, so the relation is every kept conversation on the mount. This lookup is not an ACL. `press_center` and `press_kit` in the docs are examples.
- `begin_public_contact` takes `tags: nil`. A signed-out send stores recording ids on `recording_studio_messages_public_contact_intents.tags` (`jsonb`, not null, default `{}`). `complete_public_contact(intent:, actor:)` reads that column. It still has no `tags:` argument. A missing or trashed tagged recording, or a missing or trashed mount, raises `RecordingStudioMessages::Error` with "We couldn't send that message. Start a new one." That check reads the current database row. It does not trust a stale Ruby object. It runs before identity confirmation. The intent stays open and no conversation is written.
- `create_group` and `tag` reload each tagged recording. An unsaved recording raises `ArgumentError` (`tagged recording must be saved`). A missing or trashed recording raises `ArgumentError` (`tagged recording is missing`). Existing tag rows are left in place.
- The public-contact resolver receives `tags:` only when its parameters include a `tags` keyword or a keyrest. The value is a duplicate hash. When there are no tags, the resolver receives `{}`. A lambda that only takes `mount_recording:` and `actor:` still works.

### Upgrade notes

- Bump to **0.12.0**. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
- Keep the 0.11.1 development pins. Recording Studio `v6.3.0`, Flatpack `v0.1.341`, Accessible `v0.24.1`, Notifications `v0.13.1`, Metrics `v0.6.1`, Users `v0.26.3`, Root Switchable `v0.10.0`. Keep the 0.11.2 lockfile floors for Rails `8.1.4.1` and the CVE gems.
- Pass `tags:` to `create_group` and `begin_public_contact` when the recordings are already known. Use `tagged_group_recordings` for a count that has no actor. Keep `viewable_group_recordings` for an actor who can view the mount.
- Add `tags: nil` or `**` to `public_contact_recipient_resolver` when the message center depends on those recordings. Leave a two-keyword lambda as it is.
- Leave the intent `tags` column alone. `complete_public_contact` reads it. If a tagged recording or the contact mount is missing or trashed at complete, start a new message. The visitor is not confirmed and no conversation is written.
- A failed owner grant now removes the new conversation. In `0.10.0`, `record!` could commit the conversation and a later grant failure could leave it in place.

## [0.11.2] - 2026-11-06

### Security

- Lockfiles resolve Rails `8.1.4.1`, rack `>= 3.2.8`, nokogiri `>= 1.19.5`, loofah `>= 2.25.3`, rails-html-sanitizer `>= 1.7.2`, and dummy `net-ssh >= 7.3.5`. Gemspec floors and git pins are unchanged.

### Upgrade notes

- Bump to **0.11.2**. No Messages migration. Run `bundle update rails rack nokogiri loofah rails-html-sanitizer` (and `net-ssh` in the dummy if locked).

## [0.11.1] - 2026-11-04

Engine index requires Accessible view on the mount parent. Development pins Recording Studio `v6.3.0` and Flatpack `v0.1.341`.

### Security

- `message_groups#index` loads a mount only after Accessible `:view` on the parent recording. Denial is 404. The page title still uses the parent name after that check. Conversation-only grantees (for example Casey on the dummy) now 404 on engine mount pages. That parent-view check is a product decision.

### Changed

- Development and dummy pin Recording Studio `v6.3.0` and Flatpack `v0.1.341`. Gemfile constraints stay `recording_studio >= 6.1.0` and `flat_pack >= 0.1.331`. Accessible stays `v0.24.1`. Notifications stays `v0.13.1`, Metrics `v0.6.1`, Logs `v0.7.0`, Trashable `v0.11.3`, Cache `v0.5.1` (`~> 0.5`). Admin stays `v2.6.2`. Users stays `v0.26.3`. Root Switchable stays `v0.10.0`.
- Engine controllers include `RecordingStudio::ControllerLayout` explicitly.

### Upgrade notes

- Bump to **0.11.1**. No Messages migration.
- Pin Recording Studio `v6.3.0` and Flatpack `v0.1.341`. Keep Users `v0.26.3` (`v0.27.0` puts sign-in on Default Layout) and Root Switchable `v0.10.0` (`v0.11.4` removed `layouts/recording_studio_root_switchable/blank`). Gemspec floors stay `recording_studio >= 6.1.0`, `flat_pack >= 0.1.331`, and `recording_studio_accessible ~> 0.24`.
- Terms and Conditions has no published tag that allows `recording_studio` 6.x (latest `v0.14.2` still `~> 4.2`), so Gemfiles still load `test/support/widen_recording_studio_requirement.rb`.
- Engine index with `mount_id` now 404s when the actor cannot view the parent, including conversation-only grants. `#show` still redirects when the actor cannot view the conversation.

## [0.11.0] - 2026-10-30

Flatpack `0.1.331` owns modal Turbo cache close, chat TextArea chrome, and Heading type.

### Changed

- Development and dummy pin Flatpack `v0.1.331`. The gemspec floor is `flat_pack >= 0.1.331`.
- Public contact headings on the form, verify, and sent screens render `FlatPack::Heading::Component` (`level: 1`, size `:xl` or `:"3xl"`).
- Chat composer TextArea uses `variant: :chat`. Radius follows `--chat-composer-radius`.
- Public contact modal no longer closes or unlocks scroll on `turbo:before-cache`. Flatpack Modal does that. A small hook still unhides the modal title after verify/sent hid it.

### Upgrade notes

- Bump to **0.11.0**. No Messages migration.
- Pin Flatpack `v0.1.331` (`flat_pack >= 0.1.331`). Reload kit CSS and JavaScript. Rebuild host Tailwind so Heading `text-[length:var(--text-*)]` utilities and TextArea `rounded-[var(--chat-composer-radius)]` exist.
- Drop host `turbo:before-cache` close/unlock for Flatpack Modal. Keep a title unhide if you hid the modal `h2` on a later step. Flatpack does not restore `hidden` on that heading.
- Pass `variant: :chat` on a composer TextArea instead of a long class list.

## [0.10.0] - 2026-10-29

Hosts can tag a conversation with host recordings and list only the groups that match those tags.

### Added

- Table `recording_studio_message_group_tags` (`message_group_recording_id`, `key`, `tagged_recording_id`). Unique on `(message_group_recording_id, key)`. Index on `(key, tagged_recording_id)`.
- `RecordingStudioMessages.tag(group_recording, key:, recording:)` and `untag(group_recording, key:, recording: nil)`. Keys are host vocabulary. Example keys in docs are `press_center` and `press_kit`.
- `viewable_group_recordings` and `ListGroups` take optional `tags:` (a hash of key to tagged recording). Each pair is required. Tags shrink Accessible `recordings_for` candidates. They are not an ACL.

### Upgrade notes

- Bump to **0.10.0**. Run `bin/rails generate recording_studio_messages:migrations` and `bin/rails db:migrate`.
- Accessible stays `~> 0.24`. Pass a mount. Then pass `tags:` when the host list should only show tagged conversations.
- `tag` is idempotent for the same group, key, and recording. A second `tag` on the same group and key retargets that key.
- `untag` with only `key:` removes that key. Pass `recording:` to remove the row only when it still points at that recording.

## [0.9.3] - 2026-10-29

Conversation lists use Accessible's child query for one mount.

### Changed

- `ListGroups` loads kept `MessageGroup` recordings with `RecordingStudioAccessible.recordings_for` (`minimum_role: :view`, `recordable_type` `MessageGroup`). The list sorts by latest message time, then title.
- A blank actor or a blank mount returns `[]`.
- The gemspec requires `recording_studio_accessible ~> 0.24`. Development and the dummy pin tag `v0.24.0`.

### Upgrade notes

- Bump to **0.9.3**. No Messages migration. Accessible `0.24.0` ships the same migrations as `0.21.0`.
- Pin Accessible `~> 0.24` and git tag `v0.24.0`. That release depends on `recording_studio_trashable ~> 0.10` and allows `recording_studio ~> 6.1`.
- Hosts that pass a mount keep the same visible list.
- A blank mount now returns `[]`. Pass the mount.

## [0.9.2] - 2026-10-28

Stop tracking coverage output. README pins match `main`.

### Changed

- `.gitignore` covers `coverage/` and `test/dummy/coverage/`. Those paths are untracked; files on disk are left in place.
- README upgrade notes list Core `6.1.0`, Accessible `0.21.0`, Attachable `0.21.1`, Notifications `0.13.1`, Users `0.26.3`, Metrics `0.6.1`, and Flatpack `0.1.329`.

### Upgrade notes

- Bump to **0.9.2**. No Messages migration. No host code change.

## [0.9.1] - 2026-10-28

Dummy Flatpack 0.1.329 and Users 0.26.3. Drop the Card `style:` shim.

### Removed

- Dummy `config/initializers/flatpack_card_styles.rb` and `test/dummy/test/integration/flatpack_card_styles_test.rb`. That test only covered the shim.

### Changed

- Development and dummy pin Flatpack `v0.1.329` and Users `v0.26.3` (`59c0e16`). Users 0.26.3 views pass `shadow: :md` on cards, not `style:`. Gemspec floor stays `flat_pack >= 0.1.315`. Admin stays `v2.6.2`. Root Switchable stays `v0.10.0`. Dummy Tailwind checks keep alert tokens in the Tailwind build; secondary button tokens live in Flatpack CSS.

### Upgrade notes

- Bump to **0.9.1**. No Messages migration.
- Dummy no longer maps Card `style:`. Hosts still on Users below 0.26 must stop passing `style:` to `FlatPack::Card`. Use `background:`, `shadow:`, `border:`, and `hover:`.

## [0.9.0] - 2026-10-27

### Changed

- Conversation lists, the staff message center, the inbox, and the dummy home use Recording Studio 6.1's default layout. `RecordingStudioMessages.configuration.layout` defaults to `nil`. `nil` uses `RecordingStudio.configuration.layout`, then `recording_studio/default_layout`. `false` renders no layout. A string is a layout name. A callable is invoked as `call(controller:)` and must return a String, `nil`, or `false`.
- Page titles are `content_for :title` and `content_for :subtitle`. The default layout renders one `FlatPack::PageTitle`. Back and close use `flat_pack_page_nav(round: true, style: :default, ...)`.
- The message center wrapper defaults to `h-[calc(100dvh-15.5rem)]` so the title stays below the sticky top nav and the page does not scroll. The old `8.5rem` offset was the shorter nav from before Recording Studio 6. Hosts that pass `message_center_height_class` keep their own value.
- Public contact asks Users `Services::IssueOtp` for a code and `resend_otp!` for another. Both return a result. A throttled result tells the visitor to wait. A suppressed result says email codes are required. `RecordingStudioUser.issue_otp!` is gone in Users 0.24.
- Gemspec floors are `recording_studio >= 6.1.0` and `flat_pack >= 0.1.315`. Development and the dummy pin Recording Studio `v6.1.0`, Flatpack `v0.1.315`, and `view_component` `4.19.0`.

### Removed

- `include RecordingStudio::UsesDefaultLayout`. That module is gone in Recording Studio 5.
- `recording_studio_page_nav`. That helper is gone in Recording Studio 6. The dummy still defines it so Users, Admin, and Site Settings screens that have not migrated keep a back and close row.

### Upgrade notes

- Bump to **0.9.0**. No Messages migration. Hosts still run the Notifications and Users generators listed below.
- Require `recording_studio` `>= 6.1.0` (git tag `v6.1.0`) and `flat_pack` `>= 0.1.315` (git tag `v0.1.315`). `v0.1.319` is not a published tag. `view_component` resolves at `4.19.0` (`>= 4.14, < 5`).
- Set the shell with `config.layout`. Leave it `nil` to follow the host's `RecordingStudio.configuration.layout`.
- Delete host copies of `layouts/recording_studio/default_layout` that still draw `FlatPack::PageNav` by hand. Core's layout is the shell. It sets `data-theme="rounded"` on `<html>`.
- Replace `recording_studio_page_nav(title:)` with `content_for :title` and `flat_pack_page_nav`. Put extra actions in `register_page_nav` or `content_for :page_nav_right`.
- `FlatPack::Card` no longer accepts `style:`. Use `background:`.
- These latest sibling tags still require `recording_studio` below 5, so a host Gemfile cannot resolve 6.1.0 until they publish a compatible tag. This repo's Gemfiles load `test/support/widen_recording_studio_requirement.rb` so Bundler can boot. Delete that file when the tags below allow `>= 6.1.0`.
  - `recording_studio_accessible` `v0.21.0` (`~> 4.7`, `>= 4.7.1`). Open PR 42 (`cursor/rs-6-1-default-layout-7e10`) allows 6.1 and is not tagged.
  - `recording_studio_admin` `v2.6.2` depends on `recording_studio_logs` `>= 0.4.1, < 1` (pinned `v0.7.0`, which itself requires `recording_studio ~> 4.2`)
  - `recording_studio_attachable` `v0.21.1` (`~> 4.2`)
  - `recording_studio_cache` `v0.5.1` (`~> 4.2`)
  - `recording_studio_internationalization` `v0.1.7` (`~> 4.2`)
  - `recording_studio_metrics` `v0.6.1` (`~> 4.2`)
  - `recording_studio_notifications` `v0.13.1` (`~> 4.2`)
  - `recording_studio_publishable` `v0.11.0` (`~> 4.2`)
  - `recording_studio_root_switchable` `v0.10.0` (`~> 4.1`)
  - `recording_studio_site_settings` `v0.5.1` (`~> 4.2`, and `include RecordingStudio::UsesDefaultLayout` with no `defined?` guard)
  - `recording_studio_terms_and_conditions` `v0.13.4` (`~> 4.2`)
  - `recording_studio_trashable` `v0.11.3` (`~> 4.7`)
  - `recording_studio_user` `v0.25.2` (`~> 4.2`)
- The dummy defines an empty `RecordingStudio::UsesDefaultLayout` so Site Settings 0.5.1 can load. Remove that stub when Site Settings stops including it.
- Attachable 0.21 no longer ships `Library` or `Placement` recordables. Drop those names from `config.recordable_types`. Register `RecordingStudioAttachable::Attachment` only.
- Run `bin/rails generate recording_studio_notifications:migrations` and migrate. Notifications 0.13 writes an `inbox` flag on each notice.
- Run `bin/rails generate recording_studio_user:migrations` and migrate. Users 0.24 adds a partial unique index on open OTP challenges (`index_rs_user_otp_challenges_open_purpose`).

## [0.8.3] - 2026-10-22

Widen the Metrics runtime ceiling.

### Changed

- Gemspec `recording_studio_metrics >= 0.3.0, < 1.0` (CI tested with 0.3.0). No code change.

### Upgrade notes

- Bump to **0.8.3**. No migration
- Dummy and development stay on Metrics `v0.3.1` (0.3.0)

## [0.8.2] - 2026-10-20

Allow Metrics 0.5.

### Changed

- Gemspec `recording_studio_metrics >= 0.3.0, < 0.6` so hosts can install Metrics 0.5. Dummy and development stay on Metrics `v0.3.1` (0.3.0) until Attachable widens its `< 0.4` cap.

### Upgrade notes

- Bump to **0.8.2**. No migration
- Hosts that stay on Metrics 0.3.x do not need to change
- To use Metrics 0.5, raise the host pin to a 0.5.x tag. Attachable 0.20.0 still requires Metrics `< 0.4`

## [0.8.0] - 2026-10-16

### Added

- `admin_notification_root` files `:message_received` for staff under an Admin root recording. Default `nil` keeps every recipient on the conversation root. A recording or a callable that returns one opts in. Recipients with Accessible `:view` on that recording are staff for this purpose (the same check as `Api::Access.can_view?`). The ticket owner stays on the ticket root. Tickets do not move. Notification type stays `scope: :root`. Staff copies omit `recording` when the Admin root is not the message's tree root, because Notifications requires those two to match. URL and metadata stay.

### Upgrade notes

- Bump to **0.8.0**. No migration
- Hosts and Support that want staff copies in the Admin notifications inbox set `config.admin_notification_root` to the Admin root recording, commonly `-> { RecordingStudioMessages::Api::Access.admin_root_recording }`
- Unset, filing is unchanged

## [0.7.0] - 2026-10-16

### Added

- Docs and tests for operations metric MCP tool names. RecordingStudio MCP `0.17.0` turns each identifier's single dot into a hyphen (`messages.sent_over_time` → `messages-sent_over_time`). `from`, `to`, and `interval` apply to the three timeseries only. `contact_intents.converted` is a breakdown and does not take a window.
- `public_contact_sign_in_after_verification` signs a signed-out visitor in through Devise/Warden after the public contact email code verifies (new registration or existing login). Default `false`.
- `public_contact_success_redirect_url` (String or callable receiving `mount_recording:`, `group_recording:`, `user:`, `request:`) and `public_contact_success_redirect_label` replace the single "Message sent" button on the page and in the dialog. Unset, a signed-in sender gets "View conversation" to the new conversation. Set, that button uses the URL for new and existing users. The label defaults to the translated "View conversation". A blank URL hides the button.

### Changed

- Gemspec `recording_studio_metrics >= 0.3.0, < 0.4`, GitHub pin `v0.3.1`
- `public_contact_sent_icon` still defaults to the heroicon `rocket-launch`. A path or URL — an image extension, a value starting with `/`, `http://`, or `https://`, or any other asset path — renders an image in that slot at the same size. `nil` hides the slot.

### Upgrade notes

- Bump to **0.7.0**. No migration
- Pin `recording_studio_metrics` to `>= 0.3.0, < 0.4` (git tag `v0.3.1`)
- This gem still registers definitions only. Hosts that expose Admin operations call `RecordingStudioMetrics::Api.register!(api: :operations)`
- Registration and `api_authorize` (`RecordingStudioMessages::Api::Access.can_view?`) are unchanged
- Staff with AdminRoot view see the metrics. Other actors are denied

## [0.6.0] - 2026-10-09

Operations metrics for messages, conversations, and public contact intents.

### Added
- `RecordingStudioMessages::Metrics.register!` from `config.to_prepare` (idempotent on reload)
- Site-wide operations metrics, all `expose: { api: [:operations] }`, `blast_radius: :site`
- `messages.sent_over_time` and `message_groups.created_over_time` count live `RecordingStudio::Recording` rows (`recordable_type` + `trashed_at: nil`)
- `contact_intents.submitted_over_time` and `contact_intents.converted` (`converted` / `expired` / `pending`) on `PublicContactIntent`
- `RecordingStudioMessages::Api::Access.can_view?` — AdminRoot `:view` through Accessible
- Gemspec `recording_studio_metrics ~> 0.2`, GitHub pin `v0.2.0`

### Upgrade notes
- Bump to **0.6.0**. No migration
- Hosts that expose Admin operations call `RecordingStudioMetrics::Api.register!(api: :operations)`. This gem only registers metric definitions
- Staff with AdminRoot view see the metrics. Other actors are denied

## [0.5.2] - 2026-10-08

Allow Notifications 0.4.

### Changed
- Gemspec accepts `recording_studio_notifications >= 0.3.1, < 1` so hosts can install Notifications 0.4
- Dummy and development pins move to Notifications `v0.4.0`

### Upgrade notes
- Bump to **0.5.2**. No migration
- Hosts that stay on Notifications 0.3.x do not need to change
- To use Notifications 0.4 (translated customer notification screens), pin `recording_studio_notifications` at `v0.4.0` in the host Gemfile

## [0.5.0] - 2026-10-08

Customer-facing Messages copy now lives under `recording_studio.messages.*` so hosts can translate contact forms, conversation chrome, flashes, and related screens.

### Added
- Engine ships English only in `config/locales/en.yml`
- Nested keys: `t("recording_studio.messages.contact.submit")` (not a top-level `recording_studio_messages:` namespace)
- Dummy hosts English and French via Recording Studio Internationalization, with a compact language selector in the top nav

### Upgrade notes
- Bump to **0.5.0** (minor: hosts can translate customer Messages screens). No migration
- English screens stay the same. Helper arguments that already accept custom text (`title`, `introduction`, `submit_label` on `public_contact_form` / `public_contact_modal`) still win over the locale default
- To offer another language, copy `recording_studio.messages.*` from `config/locales/en.yml` into the host (`config/locales/<locale>.yml`) and list that locale in `config.i18n.available_locales`. Dummy `test/dummy/config/locales/fr.yml` is a complete starting point
- Do not add `RecordingStudio_Internationalization` as a gem dependency of this engine. Use plain Rails I18n. Internationalization is a host (and dummy) concern
- Conversation titles, message bodies, attachment names, and notification titles stored in the database are data. This gem does not translate them. Host-configured form titles and submit labels passed into the helpers are also data
- OTP email copy is owned by Recording Studio Users, not this gem
- Staff Admin screens and recordable labels stay English

Development and dummy pins climb the Recording Studio family through layer 2. Core stays on `v4.2.2`. Dummy Flatpack moves to `v0.1.206` so chat kit copy can follow the locale. This gem's gemspec still accepts `flat_pack ~> 0.1.148`.

### Changed
- Accessible tag `v0.11.1` (gem `VERSION` `0.11.0`), Attachable tag `v0.7.1` (`0.7.0`), Notifications tag `v0.3.4` (`0.3.2`), Users tag `v0.12.5` (`0.12.3`), Admin tag `v2.0.4` (`2.0.2`), Root Switchable tag `v0.5.3` (`0.5.1`), and Site Settings tag `v0.1.3` (`0.1.0`). Bundler matches those `VERSION` constants; the git tags are newer than the constants.
- Dummy Accessible schema now includes access invitations and stores roles as strings (`view`, `edit`, `admin`). Dummy Attachable also stores `root_recording_id` plus caption, credit, and alt text.
- Gemspec widens Accessible to `~> 0.11` and Attachable to `~> 0.7` so those tags resolve.

### Upgrade notes
- Run `bin/rails generate recording_studio_accessible:migrations` and migrate. Hosts need Accessible's 0.8–0.11 migrations: `depends_on_recording_id` if missing, the access invitations table, and `recording_studio_accesses.role` as a string.
- Grant through Accessible's public services. `RecordingStudio::Access` is readonly.
- Publishable stays on `v0.3.1` in the dummy because Terms `v0.7.3` still requires `recording_studio_publishable ~> 0.3`.
- API is not a Messages dependency and is not pinned here.

## [0.4.5] - 2026-10-06

A host can open public contact in a modal. The full page stays the default.

### Added
- `public_contact_modal(mount)` renders a Flatpack modal and a button that opens it. Compose, the email code, resend, errors, and "Message sent" replace the dialog body. A signed-in person still skips the code. Closing on the code step and opening again shows that same step. After "Message sent", opening again starts a new note.

### Changed
- The sent screen says "Powered by" the site name. "View conversation" is a primary button. In the dialog, the Contact title is hidden on that step.
- The email code screen says "Verify it's you". The button says "Next". "Resend code" is a link. In the dialog, the Contact title is hidden on that step. The code, the field, and the actions have space between them.
- A notice or error in the contact dialog has space under it.
- The public contact page loads Flatpack's application stylesheet so primary buttons use the theme colors.
- `presentation=modal` on the public contact URL. A normal visit still uses the centered page. A Turbo Frame request for `public_contact` renders only that step.

### Upgrade notes
- Hosts that do not call `public_contact_modal` keep the full page. No migration.
- Include `RecordingStudioMessages::PublicContactHelper` on the host controller. The dialog needs Turbo on that page.
- One dialog per page. The frame id is `public_contact`.
- The sent screen no longer says "Your message has been sent." It says "Powered by" the site name. Site Settings supplies that name when the host has the gem.
- The email code screen no longer says "Check your email" or "Confirm & send". It says "Verify it's you", the button says "Next", and "Resend code" is a link.
- Notices and errors in the contact dialog have space under them.
- The standalone contact page includes `flat_pack/application`. Primary buttons, including "View conversation", use the theme colors.

## [0.4.1] - 2026-10-02

The dummy host mounts Site Settings and Terms. The Messages API is the same as 0.4.0.

### Added
- Dummy host gems: Site Settings `v0.1.0`, Terms and Conditions `v0.7.3`, and Publishable `v0.3.1`.
- An Admin root at `/admin`, with Site and Terms sections. Site settings follow the current Workspace.
- Dummy Flatpack pin `v0.1.196`, which Terms requires. The messages gemspec stays `~> 0.1.148`.

### Upgrade notes
- Hosts that only use Messages do not take a new dependency. Site Settings, Terms, Publishable, and Admin stay off the messages gemspec.
- No published terms are seeded, so the acceptance gate stays quiet until a live version exists.

## [0.4.0] - 2026-10-02

A mount can accept a public contact form. Signed-in people send immediately.
Signed-out people confirm an email code first, then the same send path runs once.

### Added
- `public_contact` option on `RecordingStudio::Capabilities::Messages.to`.
  Default off. `true` opts in every key. An array opts in those keys.
- `RecordingStudioMessages.public_contact_enabled?`, `begin_public_contact`,
  and `complete_public_contact`.
- `RecordingStudioMessages::PublicContact` for the code form. `submit_code!`
  and `resend!` stay on that module. The host facade does not publish them.
- `public_contact_recipient_resolver`. The first actor who is already an
  admin on the mount path calls `create_group`. Other recipients and the
  sender get an `:edit` grant, unless that grant would replace `:admin`.
- Pending rows in `recording_studio_messages_public_contact_intents`. The row
  exists only while a code is outstanding. `message_group_id` marks it sent.
  The body is cleared in that same write. A second complete returns the same
  conversation.
- Gem routes and a signed-out layout for `/public_contact`, plus
  `public_contact_form` for a host page that wants the same form.
  A successful post redirects to `GET /public_contact/sent`. A refresh
  does not send again. The sent screen centers the copy and shows a
  hero icon above the title. `public_contact_sent_icon` defaults to
  `rocket-launch`. Set it to another heroicon name, or to `nil`, to
  change that slot.
- Signed-out contact uses the Recording Studio Users public OTP API.
  A new email, an existing unconfirmed user, and an existing confirmed
  user can all send after that person proves the address. An unconfirmed
  password account is reused and confirmed in place. The password and
  `registered_with` stay as they were. The typed email is not trusted
  until `verify_otp!` succeeds. A submitted name is stored as given.
  A one-word name has no surname, and no time zone is invented. An
  existing profile is left alone. Users is not a gemspec dependency.

### Upgrade notes
- No change for hosts that do not set `public_contact`.
- To turn it on, list the mount key and set the recipient resolver.

```ruby
include RecordingStudio::Capabilities::Messages.to(
  keys: [:inbox],
  public_contact: [:inbox]
)

RecordingStudioMessages.configure do |config|
  config.public_contact_recipient_resolver = lambda { |mount_recording:, actor:|
    [User.find_by(email: "admin@admin.com")].compact
  }
end
```

- Mount Recording Studio Users and set `otp_enabled` before signed-out
  visitors can send. Run `bin/rails generate recording_studio_messages:migrations`
  and migrate.

## [0.3.1] - 2026-09-25

Hosts can lock membership on a Messages mount key so conversations under that
message center cannot invite or manage Accessible grants from the chat UI or Accessible
manage-access screens.

### Added
- `membership_locked` option on `RecordingStudio::Capabilities::Messages.to`
  (default unlocked). Pass key names or `true` for every key on that type.
- When a mount key is locked: the panel hides **+ Access** / avatars, and
  Messages wraps Accessible `access_management_authorizer` to deny
  manage/grant/update/revoke for `MessageGroup`s under that mount.
- `RecordingStudioMessages.allow_membership_change` for trusted paths
  (`CreateGroup` owner grant; Support `sync_staff_grants` later).

### Upgrade notes
- No required host changes. Default mounts stay unlocked.
- To lock a mount key (for example Support tickets):

```ruby
include RecordingStudio::Capabilities::Messages.to(
  keys: [:support],
  membership_locked: [:support]
)
```

- Trusted grants under a locked mount must call
  `RecordingStudioMessages.allow_membership_change { ... }`.
  `create_group` already does this for the owner grant.

## [0.3.0] - 2026-09-04

The dummy host now uses Recording Studio Users for shared password auth, and
Messages follows the current Recording Studio dependency family.

### Added
- Recording Studio Users `0.8.2` from
  [v0.8.2](https://github.com/bowerbird-app/RecordingStudio_users/releases/tag/v0.8.2).
- Users People, Profile, Identity, registration, confirmation, and optional OTP
  migrations in the dummy host.
- Accessible's `depends_on_recording_id` migration from `0.8.0`.

### Changed
- Dummy `/users/sign_in` and `/users/sign_up` use
  `recording_studio_user_auth_for :users`. The copied Devise login view is gone;
  Users `0.8.2` renders those screens in `layouts/recording_studio_user/auth`
  (one full-viewport centered chrome). The host `application` layout is not
  nested around them.
- Dummy Propshaft rewrites Flatpack's logical CSS `@import` paths to digested
  URLs so `variables`, `rich_text`, and `content_editor` load without 404s.
- Chat message centers fill the viewport under PageNav (`h-[calc(100dvh-8.5rem)]` on the
  message center wrapper) so the composer sits on the bottom edge. The wrapper is also
  `w-full min-w-0` so Flatpack's fluid split can shrink. Chat::Layout's stacked
  Back to conversations stays visible; do not hide it and do not fork the split
  CSS.
- Dummy profile screens use core `recording_studio/default_layout`. Root
  Switchable uses its own blank shell so PageNav is not stacked. Home Staff
  message center and Inbox buttons use Flatpack `href` so they are real links.
- Dummy Tailwind scans system gem paths so mounted engine utilities such as
  `pt-16` are in the build.
- Updated Core to `4.2.1`, Accessible to `0.9.1`, Attachable to `0.5.1`,
  Notifications to `0.3.1`, Root Switchable to `0.5.1`, Admin to `2.0.2`,
  Users to `0.8.2`, and Flatpack to `0.1.148`. Root and dummy lockfiles update
  all dependencies.

### Upgrade notes
- Bump Messages to `0.3.0` and use the dependency versions above.
- Pin Flatpack with `tag: "v0.1.148"`. Chat::Layout `:split` is fluid from
  `sm` (`clamp(12rem, 30%, 16rem)` plus `minmax(0, 1fr)`). Do not restore a
  `280px` grid in Messages CSS. Pass `split_breakpoint: :md` only if a host
  must keep the old stacking point.
- The message center wrapper is `w-full min-w-0` plus the existing height class. Keep
  `min-w-0` on any flex or grid parent so the card can shrink.
- Do not hide Chat::Layout's stacked Back to conversations. Below the split
  breakpoint (`sm` by default), that control returns to the conversation list.
  Core PageNav Back leaves the message center.
- Pin Users with `tag: "v0.8.2"`. Auth screens use the gem auth layout; do not
  wrap them in a second full-viewport host shell.
- Run `bin/rails generate recording_studio_accessible:migrations`, then
  `bin/rails db:migrate`, for `depends_on_recording_id`.
- Hosts adopting Users should skip Devise sessions, registrations, and
  passwords, call `recording_studio_user_auth_for :users`, mount the Users
  engine, register People and Profile, run its migrations, and remove copied
  Devise auth views. Add the OmniAuth callbacks controller only when the User
  model is `:omniauthable`.

## [0.2.1] - 2026-09-02

Cloud Agent Builds for this gem now match Billing 0.9.13. Conversations, mounts,
and screens are unchanged.

### Added
- `.cursor/fetch-skills.sh`, `.cursor/install.sh`, `.cursor/start.sh`, and
  `.cursor/environment.json` for Cloud Agent boot. Install skips apt,
  ruby-build, db:prepare, and tailwind when Ruby, bundle, and Postgres are
  already usable. A skippable provision failure does not fail the Build.
  Fetch-skills always runs last. Start only brings PostgreSQL up.

### Upgrade notes
- No host or schema changes. Rebuild the Cloud Agent environment with Draft
  off so Build loads the pack.

## [0.2.0] - 2026-08-22

Conversations land. One gem, keyed mounts, Accessible membership, Attachable files, and a Flatpack chat panel.

### Added
- `:messages` capability. Host types include `RecordingStudio::Capabilities::Messages.to`
- `MessageMount` (keyed child), `MessageGroup` (Accessible conversation), `Message` (Attachable line)
- `ensure_message_mount`, `create_group`, `send_message`, and `granted_actors`
- `:message_received` notification type. Send calls `RecordingStudioNotifications.notify_each` for other granted actors
- Flatpack `Chat::Panel` screens (header, messages, composer). Header faces use `recording_studio_accessible_avatars`
- Dummy staff message center and inbox that prove two mounts at once, with seeded people, an agent, lines, and one attachment
- `message_groups#index` is Flatpack `Chat::Layout` `:split`. Accessible `:view` scopes the sidebar. Sidebar rows are `Chat::InboxRow` only. The panel slot is `Chat::Panel`. Hollow empty-grant conversations stay off the sidebar
- `viewable_group_recordings(actor:, mount_recording:)` scopes that list. Dummy support mount seeds two real conversations so the list is not a single jump to a panel
- Send replaces the Chat::Panel thread and composer over Turbo so the new line lands in place. There is no Action Cable in this version
- InboxRow clicks target the `messages-message-center-panel` turbo frame. Layout Stimulus `openPanel` / `showPanel` shows the conversation under `md` without a full show visit

### Changed
- README is the product guide for mounts, enablement, and the dummy proof
- Core PageNav is the one back on the message center. Chat::Header has no `back_href`. Chat::Layout's injected mobile Back is hidden so the two do not stack
- Dummy puts `data-theme="rounded"` on the `html` element. Core default layout only sets it on `body`, which is not enough for Flatpack named themes
- Flatpack pin moves to [PR #159](https://github.com/bowerbird-app/flatpack/pull/159) (`~> 0.1.135`, HEAD `daceb04b76578b2d7adfa42a65e1f66f42d24f23`) so rounded rebinds primary-wired tokens (charcoal Send and mine bubbles). No Messages CSS fork

### Upgrade notes
- Bump to `0.2.0` and keep the family pins from 0.1.0, except Flatpack
- Point host and dummy Gemfiles at Flatpack PR `#159` HEAD (`0.1.135`, ref `daceb04b76578b2d7adfa42a65e1f66f42d24f23`). Do not use a merge commit or `tag: "v0.1.135"` — that tag does not exist. Do not stay on `v0.1.133` if you want charcoal rounded CTAs
- Put `data-theme="rounded"` on `html`. Body-only theme is not enough. The dummy helper is the host workaround while core leaves `<html>` bare
- Send now answers Turbo by replacing `conversation-<id>-messages` and the composer. Do not add Action Cable. HTML posts still redirect with a flash
- Open a mount on `message_groups#index` (`?mount_id=`). Do not jump straight to show when a message center has conversations. Index uses Accessible `:view` on each `MessageGroup`
- InboxRow must set `turbo_frame` to `messages-message-center-panel`. A row click must not full-visit show and remount the split message center
- Include `RecordingStudio::Capabilities::Messages.to` on each host type that should hold a mount
- Register `MessageMount`, `MessageGroup`, `Message`, and `RecordingStudioAttachable::Attachment` in `recording_studio.rb`
- Run `recording_studio_messages:migrations` plus Accessible, Attachable, and Notifications migrations
- Mount Messages, Accessible, and Attachable
- Do not add a Notifications → Messages edge
- Do not add Participant recordables. Grants on the conversation are the membership list
- v1 has no realtime, typing, read receipts, email channel, or Admin slice

## [0.1.0] - 2026-08-22

First version of Recording Studio Messages. The engine is renamed from the addon template. Family pins are real. Threads, groups, and screens are not in this slice.

### Added
- Engine identity `recording_studio_messages` / `RecordingStudioMessages`
- Gemspec pins: `recording_studio ~> 4.2`, `recording_studio_accessible ~> 0.7.0`, `recording_studio_attachable ~> 0.4`, `recording_studio_notifications ~> 0.2.5`, `flat_pack ~> 0.1.133`
- Dummy GitHub tags for the same family, plus Root Switchable `v0.5.0` for host chrome

### Changed
- Renamed the engine from the addon template to `recording_studio_messages`
- Dummy authenticated pages use Recording Studio's default layout chrome and load Flatpack CSS/JS (including `flat_pack/application` and Turbo)
- Configuration hooks come from `RecordingStudio::Hooks` in core

### Removed
- Leftover template identity in the public README and gemspec
- Dummy starter docs pages and custom `flat_pack_sidebar` shell
- Copied Hooks, BaseService, example service, and engine sample home controller
- Example engine pages migration

### Upgrade notes
- Point host and dummy Gemfiles at Recording Studio `v4.2.0`, Accessible `v0.7.0`, Attachable `0.4.0`, Notifications `v0.2.5`, and Flatpack `v0.1.133`
- Declare the gemspec constraints above. GitHub hosting is not a reason to skip them
- There is no `recording_studio_flatpack` gem; depend on `flat_pack`
- Do not add a Notifications → Messages edge
- Do not enable Message types in this slice

[Unreleased]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.60.0...HEAD
[0.60.0]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.59.0...v0.60.0
[0.59.0]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.58.9...v0.59.0
[0.57.3]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.57.2...v0.57.3
[0.57.2]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.57.1...v0.57.2
[0.57.1]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.57.0...v0.57.1
[0.57.0]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.15...v0.57.0
[0.56.14]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.13...v0.56.14
[0.56.13]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.12...v0.56.13
[0.56.12]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.11...v0.56.12
[0.56.11]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.10...v0.56.11
[0.56.10]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.9...v0.56.10
[0.56.9]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.8...v0.56.9
[0.56.8]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.7...v0.56.8
[0.56.7]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.6...v0.56.7
[0.56.6]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.5...v0.56.6
[0.56.5]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.4...v0.56.5
[0.56.4]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.3...v0.56.4
[0.56.3]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.2...v0.56.3
[0.56.2]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.1...v0.56.2
[0.56.1]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.56.0...v0.56.1
[0.37.0]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.36.0...v0.37.0
[0.36.0]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.35.0...v0.36.0
[0.25.0]: https://github.com/bowerbird-app/RecordingStudio_messages/releases/tag/v0.25.0
[0.8.3]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.8.2...v0.8.3
[0.8.0]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.7.0...v0.8.0
[0.6.0]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.5.2...v0.6.0
[0.5.2]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.5.1...v0.5.2
[0.5.1]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.4.6...v0.5.0
[0.4.5]: https://github.com/bowerbird-app/RecordingStudio_messages/compare/v0.4.4...v0.4.5
[0.4.1]: https://github.com/bowerbird-app/RecordingStudio_messages/releases/tag/v0.4.1
[0.4.0]: https://github.com/bowerbird-app/RecordingStudio_messages/releases/tag/v0.4.0
[0.3.1]: https://github.com/bowerbird-app/RecordingStudio_messages/releases/tag/v0.3.1
[0.2.1]: https://github.com/bowerbird-app/RecordingStudio_messages/releases/tag/v0.2.1
[0.3.0]: https://github.com/bowerbird-app/RecordingStudio_messages/releases/tag/v0.3.0
[0.2.0]: https://github.com/bowerbird-app/RecordingStudio_messages/releases/tag/v0.2.0
[0.1.0]: https://github.com/bowerbird-app/RecordingStudio_messages/releases/tag/v0.1.0
