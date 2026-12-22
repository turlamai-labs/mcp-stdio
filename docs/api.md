# API

Require mcp-stdio. A tool contains a name, description, JSON Schema object and a handler accepting a JSON object. The handler returns an MCP result object; text-result constructs a text response with optional #:error?.

serve takes #:name, #:version, #:tools, optional #:in, #:out, #:log ports and #:max-frame-bytes (positive integer, default 1048576). It runs synchronously to EOF. Oversized input frames are discarded through LF and rejected; subsequent frames can be processed. CRLF is accepted.

The per-session lifecycle is new -> initializing -> ready. initialize advertises 2024-11-05; notifications/initialized transitions to ready. Duplicate initialization and premature tool discovery/calls are rejected. Ping remains available. Valid notifications are silent and do not invoke tools.

Tool handlers run with current output and error ports redirected to the log port. Applications must validate arguments, authorize operations, enforce user approval and own audit policy. Initialization requires a string protocolVersion, an object capabilities, and a clientInfo object with string name and version. Invalid initialization returns -32602 without advancing the session. Cancellation and concurrent dispatch are not yet implemented. Initial CI passed; newer tests and real consumer compatibility remain pending.

### Tools from a Keel operation table

Require `mcp-stdio/operations`. `tools-from-operations` takes a Keel `operation-table` and returns one tool per operation, sorted by name, so that an application's CLI and its MCP server expose the same operations with the same validation.

Each tool's input schema is derived from the operation's declared parameters: Int64 → integer, Float64 → number, String → string, Bool → boolean, Null and Unit → null, lists → array, maps → object with `additionalProperties`, records → closed object with `required` listing every non-optional field, enums → string enum, Optional is transparent and Value is an untyped schema. Bytes has no JSON form; a table containing a Bytes parameter raises `exn:fail:contract` when tools are built, so define an explicit encoding instead.

Handlers convert the MCP argument object (symbol or string keys, JSON null) into Keel's canonical value, call the operation through Keel — which validates the arguments before and the result after the handler runs — and return the result as JSON text. Keel errors (`invalid-args`, `unknown-operation`, `internal-error` and application error codes) are returned as JSON text with `code`, `message` and `data`, with `isError` set, so the agent sees the same error contract as a CLI caller.

The optional `#:allowed?` predicate receives each operation and decides whether it becomes a tool; use it to expose only the permissions a session may use (for example read-only tools). Authorization decisions stay with the application; the predicate only filters. `operation->input-schema` and `type->json-schema` are provided for applications that need the schema without building tools.

### Tool attempt observer

Optional `#:on-tool-attempt` accepts a two-argument procedure (requested name and raw arguments). It runs synchronously after session initialization and request-envelope validation but before tool lookup rejection or dispatch, including unknown names and invalid argument shapes. Its return value is ignored. An exception prevents dispatch and returns JSON-RPC -32603 with a generic message. Callback stdout/stderr are redirected to the configured log port. The default is a no-op. Notifications, pre-initialization calls and malformed request envelopes are not observed. Applications own audit persistence, redaction and authorization; never blindly log credential-bearing arguments.
