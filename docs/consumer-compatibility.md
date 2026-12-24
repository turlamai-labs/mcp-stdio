# Consumer compatibility

## TermPilot

Source reviewed: backend/mcp.rkt in turlamai-labs/termpilot.

The existing server advertises MCP 2024-11-05 and exposes six tools. Its successful tools/call response wraps the content object inside result.tools, whereas MCP expects result.content directly. Its handler failures use JSON-RPC -32000 with exception text; the shared server returns a sanitized tool result with isError. Unknown methods are silently ignored by the old implementation. The shared server also enforces initialization before dispatch.

Migration must explicitly test these behavior changes against existing clients rather than silently preserve a nonstandard envelope. Preserve the existing host lookup, timeout validation, SSH agent authentication, session-log path validation, AI redaction and approval policies. Do not execute remote commands or access real logs in the compatibility fixture.

## FlashPilot

The synthetic fixture in tests/consumer-contract.rkt covers initialization, discovery and the JSON-in-text result envelope for flashpilot_validate. It does not exercise the diagnostic engine or real ECU transport. Product adoption and CI are still pending.

## Autarx

Source reviewed: racket/autarx/mcp.rkt in turlamai-labs/autarx.

Twelve tools are exposed, including patch_plan (read-only) and patch_apply (writes with backups). Preserve semantic JSON payload strings, argument defaults, review/backup behavior and best-effort audit logging. The existing server audits even unknown tool attempts; the shared server rejects unknown tools before handler dispatch. Migration must explicitly preserve this audit coverage. The legacy "bye" sentinel, null-id handling, empty object/array encoding, exception text and initialization behavior differ from the shared implementation. Compare parsed envelopes and payloads rather than key ordering, and test legacy CLI shutdown separately. Never run patch_apply against a real workspace during qualification.

## Release gate

Require clean package installation, three-platform tests and documentation build. For each consumer, compare discovery schema and read-only synthetic results, check errors and notification behavior, and retain a rollback path. No product migration is claimed by this document.
