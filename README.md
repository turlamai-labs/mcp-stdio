# mcp-stdio

**English** · [简体中文](README.zh-CN.md)

A small Racket library for serving Model Context Protocol tools over standard input and output. Supports MCP 2024-11-05 with newline-delimited JSON-RPC.

## Status

Development preview, published in the [Racket package
catalog](https://pkgs.racket-lang.org/). Initial three-platform CI passed; the
newer framing and lifecycle changes and consumer compatibility checks remain
pending.

## Install

From the catalog: `raco pkg install mcp-stdio`.

From source, clone the repository and run from its root:

```sh
raco pkg install --auto --name mcp-stdio --link "$PWD"
raco test -p mcp-stdio
```

On Windows PowerShell use the absolute repository path, for example `"$($PWD.Path)"`.

## Example

```racket
#lang racket/base
(require mcp-stdio)
(serve #:name "example" #:version "0.1"
       #:tools (list (tool "echo" "Echo a message"
                           (hasheq 'type "object"
                                   'properties (hasheq 'message (hasheq 'type "string"))
                                   'required '("message"))
                           (lambda (args)
                             (define msg (hash-ref args 'message #f))
                             (if (string? msg)
                                 (text-result msg)
                                 (text-result "Invalid message" #:error? #t))))))
```

The server waits for initialize and notifications/initialized before tool calls. Ping is allowed before initialization. Input frames are capped at 1 MiB by default; configure #:max-frame-bytes as needed. Tool output and diagnostics are separated from protocol stdout. Application authorization, approval, audit and input schema enforcement remain with the caller.

## Tools from a Keel operation table

When the application describes its operations with [Keel](https://github.com/turlamai-labs/keel) (`keel/operation`), the same table that drives its CLI also drives its MCP server:

```racket
#lang racket/base
(require keel/operation mcp-stdio mcp-stdio/operations)
(serve #:name "example" #:version "0.1"
       #:tools (tools-from-operations table
                                       #:allowed? read-only-operation?))
```

Each operation becomes one tool with an input schema derived from its declared parameter types. Arguments are validated by Keel before the handler runs and the result after it; errors are returned as JSON text with `code`, `message` and `data` and `isError` set, so an agent sees the same contract as a CLI caller. `#:allowed?` filters which operations a session exposes; authorization stays with the application.

Clients, HTTP transport, cancellation, resources and prompts are outside this initial scope.

[API notes](docs/api.md) · [Implementation tracker](https://github.com/turlamai-labs/mcp-stdio/issues/1)

MIT — see LICENSE.
