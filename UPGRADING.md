# Upgrading Recording Studio Messages

## 0.58.8

Bump to **0.58.8**. Hosts that render Dashboard `:messages_overview` pick up fragment caching from the new `cache_key`. Hosts that call `message_center_rows` more than once in one request reuse the first list. There is no Messages migration. No new ENV.

## 0.58.7

Bump to **0.58.7**. MCP and OpenAPI clients that keyed off the old display titles should use the new strings. Hosts that pass `titles:` for those actions keep their overrides. There is no Messages migration. No new ENV.
