#lang racket/base

(require rackunit
         json
         keel/operation
         keel/schema
         keel/value
         racket/list
         "../main.rkt"
         "../operations.rkt")

(define TaskStatus (schema-enum 'TaskStatus '(backlog active done)))

(define Task
  (schema-record
   'Task
   (list (schema-field 'id Int64)
         (schema-field 'title String)
         (schema-field 'done Bool)
         (schema-field 'status (reference-type 'TaskStatus))
         (schema-field 'notes (optional-type String)))))

(define schema (make-app-schema "mcp-test" 1
                               #:records (list Task)
                               #:enums (list TaskStatus)))

(define echo
  (make-operation 'echo
                  (list (schema-parameter 'text String)
                        (schema-parameter 'times (optional-type Int64)))
                  (list-type String)
                  #:description "Repeat text"
                  #:handler
                  (lambda (input)
                    (make-list (hash-ref input "times" 1) (hash-ref input "text")))))

(define add
  (make-operation 'add
                  (list (schema-parameter 'a Int64) (schema-parameter 'b Int64))
                  Int64
                  '("overflow")
                  #:permission 'write
                  #:handler
                  (lambda (input)
                    (define total (+ (hash-ref input "a") (hash-ref input "b")))
                    (if (> total 100)
                        (make-app-error "overflow" "too big" (hash "total" total))
                        total))))

(define make-task
  (make-operation 'make-task
                  (list (schema-parameter 'title String)
                        (schema-parameter 'status (reference-type 'TaskStatus)))
                  (reference-type 'Task)
                  #:permission 'sensitive
                  #:handler
                  (lambda (input)
                    (hash "id" 1 "title" (hash-ref input "title")
                          "done" #f "status" (hash-ref input "status")))))

(define table (make-operation-table (list echo add make-task) schema))

(define tools (tools-from-operations table))
(check-equal? (map tool-name tools) '("add" "echo" "make-task"))
(check-equal? (tool-description (cadr tools)) "Repeat text")

;; Input schemas: closed objects, optional parameters not required, records
;; and enums resolved against the table's schema.
(define echo-schema (tool-schema (cadr tools)))
(check-equal? (hash-ref echo-schema 'type) "object")
(check-equal? (hash-ref (hash-ref echo-schema 'properties) 'text) (hasheq 'type "string"))
(check-equal? (hash-ref (hash-ref echo-schema 'properties) 'times) (hasheq 'type "integer"))
(check-equal? (hash-ref echo-schema 'required) '("text"))
(check-false (hash-ref echo-schema 'additionalProperties))

(define task-schema (tool-schema (caddr tools)))
(check-equal? (hash-ref (hash-ref task-schema 'properties) 'status)
              (hasheq 'type "string" 'enum '("backlog" "active" "done")))
(check-equal? (hash-ref (hash-ref (hash-ref task-schema 'properties) 'status) 'enum)
              '("backlog" "active" "done"))

;; Filtering by permission keeps the application in charge of authorization.
(check-equal? (map tool-name (tools-from-operations table
                                                   #:allowed?
                                                   (lambda (operation)
                                                     (eq? (operation-permission operation) 'read))))
              '("echo"))

;; Handlers: arguments arrive as MCP jsexprs and results come back as JSON
;; text; Keel validation errors become error results.
(define echo-tool (cadr tools))
(define echoed ((tool-handler echo-tool) (hasheq 'text "hi" 'times 2)))
(check-false (hash-ref echoed 'isError))
(check-equal? (hash-ref (car (hash-ref echoed 'content)) 'text) "[\"hi\",\"hi\"]")

(define add-tool (car tools))
(check-equal? (hash-ref (car (hash-ref ((tool-handler add-tool) (hasheq 'a 2 'b 3)) 'content)) 'text)
              "5")
(define overflow ((tool-handler add-tool) (hasheq 'a 60 'b 50)))
(check-true (hash-ref overflow 'isError))
(define overflow-text (hash-ref (car (hash-ref overflow 'content)) 'text))
(check-equal? (hash-ref (read-json (open-input-string overflow-text)) 'code) "overflow")

;; Keel rejects arguments before the handler runs.
(define bad ((tool-handler echo-tool) (hasheq 'text 1)))
(define bad-text (hash-ref (car (hash-ref bad 'content)) 'text))
(check-true (hash-ref bad 'isError))
(check-equal? (hash-ref (read-json (open-input-string bad-text)) 'code) "invalid-args")

;; A record argument passes through JSON text as a map.
(define task-result
  ((tool-handler (caddr tools)) (hasheq 'title "Ship" 'status "active")))
(check-false (hash-ref task-result 'isError))
(check-equal? (hash-ref (read-json (open-input-string
                                    (hash-ref (car (hash-ref task-result 'content)) 'text)))
                       'status)
              "active")

;; Bytes parameters are rejected when building tools, not at call time.
(check-exn exn:fail:contract?
          (lambda ()
            (tools-from-operations
             (make-operation-table
              (list (make-operation 'blob (list (schema-parameter 'raw Bytes)) Unit
                                    #:handler (lambda (_) app-null)))))))
