#lang scribble/manual
@title{mcp-stdio}
@author{turlamai}
@defmodule[mcp-stdio]

A synchronous MCP 2024-11-05 tool server using newline-delimited JSON-RPC over standard input and output.

@section{Example}
@racketblock[
(require mcp-stdio)
(serve #:name "example" #:version "0.1"
       #:tools (list (tool "echo" "Echo"
                           (hasheq 'type "object")
                           (lambda (args)
                             (text-result (hash-ref args 'message ""))))))
]

@section{Server contract}
The @racket[serve] procedure accepts @racket[#:name], @racket[#:version],
and @racket[#:tools], with optional @racket[#:in], @racket[#:out],
@racket[#:log], and @racket[#:max-frame-bytes].
The default input frame limit is 1048576 bytes; oversized frames are
discarded through the next newline and rejected. The server runs until
end of input.

A session requires an initialize request containing protocolVersion,
capabilities, and clientInfo (name and version), followed by a
notifications/initialized notification. Tool discovery and calls are
rejected until initialization completes. Ping remains available.
The server advertises protocol version 2024-11-05.

@section{Tools and security}
A @racket[tool] holds its name, description, input schema and handler.
Handlers receive a JSON object and return a JSON-compatible result.
Use @racket[text-result] to construct a text result, optionally with
@racket[#:error?] set to true.

Handler output is redirected to the log port. Applications remain
responsible for validating tool arguments, authorization, approval and
audit policy. This library does not implement concurrent dispatch,
cancellation, HTTP transport, resources or prompts.

@section{Tool attempt observer}
The optional @racket[#:on-tool-attempt] procedure accepts the requested tool name and raw arguments. It runs before dispatch or rejection of an unknown tool or invalid arguments, after initialization and envelope validation. Its return value is ignored. An exception blocks dispatch and returns JSON-RPC error -32603 without exposing the exception. Output is redirected to the log port. The default callback does nothing. Notifications, malformed envelopes and pre-initialization calls are not observed. Applications are responsible for audit durability and redaction of sensitive arguments.

@section[#:tag "operations"]{Tools from a Keel operation table}
@defmodule[mcp-stdio/operations]

@defproc[(tools-from-operations [table operation-table?]
                                [#:allowed? allowed? (-> operation? any/c) (lambda (op) #t)])
         (listof tool?)]{
Builds one tool per operation of a Keel @racket[operation-table], sorted by
name, so an application's CLI (through @racket[keel/cli]) and its MCP server
expose the same operations with the same validation. Each tool's input schema
is derived from the declared parameter types. @racket{#:allowed?} receives
each operation and decides whether it becomes a tool; authorization itself
stays with the application.
}

@defproc[(operation->input-schema [operation operation?] [table operation-table?]) hash?]{
The JSON Schema object for one operation's arguments: a closed object whose
@racket{required} lists every non-optional parameter.
}

@defproc[(type->json-schema [type keel-type?] [schema app-schema?]) hash?]{
JSON Schema for one Keel type. Int64 maps to integer, Float64 to number,
String to string, Bool to boolean, Null and Unit to null, lists to array,
maps to an object with @racket{additionalProperties}, records to a closed
object, enums to a string enum. Optional is transparent and Value is untyped.
Bytes has no JSON form and raises @racket[exn:fail:contract].

Handlers convert MCP arguments to Keel values, call the operation through
Keel and return the result as JSON text. Keel errors are returned as JSON
text with @racket{code}, @racket{message} and @racket{data}, with
@racket{isError} set.
}
