# Upgrading Recording Studio Messages

## 0.60.0

Bump to **0.60.0**. Hosts that want a center-specific preference type pass `notification_type:` on `register_message_center` and register that type with Notifications. Existing sends keep `:message_received` and `:message_received_personal` when the center omits the option. There is no Messages migration. No new ENV.

## 0.59.0

Bump to **0.59.0**. This is a breaking change. Remove any host assignment of `config.admin_notification_root`. Stop registering or listening for `:message_received_staff`. Drop `notices.staff_body` and `notifications.message_received_staff` from host locales. There is no Messages migration. No new ENV.

## 0.58.9

Bump to **0.58.9**. Hosts that render Dashboard `:messages_overview` pick up fragment caching from the new `cache_key`. Hosts that call `message_center_rows` more than once in one request reuse the first list. There is no Messages migration. No new ENV.

## 0.58.8

Bump to **0.58.8**. The picker loading rows show a gap between the two shimmer bars. Hosts that override `message_centers/loading` should keep that gap. There is no Messages migration. No new ENV.

## 0.58.7

Bump to **0.58.7**. MCP and OpenAPI clients that keyed off the old display titles should use the new strings. Hosts that pass `titles:` for those actions keep their overrides. There is no Messages migration. No new ENV.
