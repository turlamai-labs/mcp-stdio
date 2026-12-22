#lang racket/base

;; Tools from a Keel operation table. Every operation becomes one MCP tool:
;; its name, description, an input schema derived from the typed parameters,
;; and a handler that validates through Keel and returns JSON text. The
;; table's permission levels are exposed so an application can filter with
;; #:allowed?; authorization itself stays with the application.

(require keel/error
         keel/json
         keel/operation
         keel/schema
         keel/value
         racket/list
         racket/string
         "main.rkt")

(provide tools-from-operations
         operation->input-schema
         type->json-schema)

;; JSON Schema for one Keel type. Bytes has no JSON form and is rejected
;; here; an application that needs byte arguments defines its own encoding.
(define (type->json-schema type schema)
  (cond
    [(equal? type Int64) (hasheq 'type "integer")]
    [(equal? type Float64) (hasheq 'type "number")]
    [(equal? type String) (hasheq 'type "string")]
    [(equal? type Bool) (hasheq 'type "boolean")]
    [(or (equal? type Null) (equal? type Unit)) (hasheq 'type "null")]
    [(equal? type Bytes)
     (raise-arguments-error 'tools-from-operations
                            "Bytes parameters have no JSON form; define an explicit encoding"
                            "type" "Bytes")]
    [(equal? type Value) (hasheq)]
    [(list-type? type)
     (hasheq 'type "array" 'items (type->json-schema (list-type-element type) schema))]
    [(map-type? type)
     (hasheq 'type "object"
             'additionalProperties (type->json-schema (map-type-value type) schema))]
    [(optional-type? type) (type->json-schema (optional-type-element type) schema)]
    [(reference-type? type) (reference->json-schema (reference-type-name type) schema)]))

(define (reference->json-schema name schema)
  (define record (findf (lambda (record) (string=? (schema-record-name record) name))
                       (app-schema-records schema)))
  (define enum (findf (lambda (enum) (string=? (schema-enum-name enum) name))
                      (app-schema-enums schema)))
  (cond
    [record
     (hasheq 'type "object"
             'properties
             (for/hasheq ([field (in-list (schema-record-fields record))])
               (values (string->symbol (schema-field-name field))
                       (type->json-schema (schema-field-type field) schema)))
             'required
             (for/list ([field (in-list (schema-record-fields record))]
                        #:unless (optional-type? (schema-field-type field)))
               (schema-field-name field))
             'additionalProperties #f)]
    [enum (hasheq 'type "string" 'enum (schema-enum-cases enum))]
    [else (error 'tools-from-operations "unknown reference: ~a" name)]))

;; The input schema of one operation: an object with the declared parameters,
;; closed to unknown keys. `required` is only present when at least one
;; parameter is mandatory, so every-operation-optional tools produce a plain
;; object schema.
(define (operation->input-schema operation table)
  (define schema (operation-table-schema table))
  (define parameters (schema-command-parameters (operation-command operation)))
  (define required
    (for/list ([parameter (in-list parameters)]
               #:unless (optional-type? (schema-parameter-type parameter)))
      (schema-parameter-name parameter)))
  (apply hasheq
         (append (list 'type "object"
                       'properties
                       (for/hasheq ([parameter (in-list parameters)])
                         (values (string->symbol (schema-parameter-name parameter))
                                 (type->json-schema (schema-parameter-type parameter) schema))))
                 (if (null? required) '() (list 'required required))
                 (list 'additionalProperties #f))))

;; MCP arguments arrive as a jsexpr with symbol or string keys. Keel wants a
;; canonical map with string keys and app-null for JSON null.
(define (jsexpr->app-value value)
  (cond
    [(eq? value 'null) app-null]
    [(null? value) '()]
    [(pair? value) (map jsexpr->app-value value)]
    [(hash? value)
     (for/hash ([(key item) (in-hash value)])
       (values (if (symbol? key) (symbol->string key) key)
               (jsexpr->app-value item)))]
    [else value]))

(define (operation->tool operation table)
  (define name (schema-command-name (operation-command operation)))
  (tool name
        (operation-description operation)
        (operation->input-schema operation table)
        (lambda (args)
          (define result (call-operation table name (jsexpr->app-value args)))
          (if (call-result-ok? result)
              (text-result (app-value->json-string (call-result-value result)))
              (text-result (app-value->json-string
                            (hash "code" (app-error-code (call-result-value result))
                                  "message" (app-error-message (call-result-value result))
                                  "data" (app-error-data (call-result-value result))))
                           #:error? #t)))))

(define (tools-from-operations table #:allowed? [allowed? (lambda (operation) #t)])
  ;; One tool per operation whose permission the application allows, sorted
  ;; by name so tools/list is stable.
  (for/list ([name (in-list (operation-table-names table))]
             #:when (allowed? (lookup-operation table name)))
    (operation->tool (lookup-operation table name) table)))
