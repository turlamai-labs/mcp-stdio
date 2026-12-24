# mcp-stdio

[English](README.md) · **简体中文**

通过标准输入输出提供 Model Context Protocol 工具服务的轻量 Racket 库。支持 MCP 2024-11-05，采用换行分隔的 JSON-RPC 消息。

## 状态

开发预览版，已发布至 [Racket 软件包目录](https://pkgs.racket-lang.org/)。初版三平台 CI 已通过，新增消息边界和生命周期功能以及下游兼容性仍待验收。

## 安装

从包目录安装：`raco pkg install mcp-stdio`。

从源码安装，克隆仓库并在根目录执行：

```sh
raco pkg install --auto --name mcp-stdio --link "$PWD"
raco test -p mcp-stdio
```

Windows PowerShell 下使用仓库绝对路径，例如 `"$($PWD.Path)"`。

## 示例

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

服务端在 initialize 和 notifications/initialized 完成后允许工具调用。初始化前允许 Ping。默认输入消息上限为 1 MiB，可通过 #:max-frame-bytes 配置。工具输出与诊断日志和协议 stdout 隔离。应用权限、用户审批、审计和参数 Schema 校验由调用方负责。

## 从 Keel 操作表生成工具

应用用 [Keel](https://github.com/turlamai-labs/keel)（`keel/operation`）描述自己的操作后，驱动 CLI 的那张操作表也可以直接驱动 MCP 服务：

```racket
#lang racket/base
(require keel/operation mcp-stdio mcp-stdio/operations)
(serve #:name "example" #:version "0.1"
       #:tools (tools-from-operations table
                                       #:allowed? read-only-operation?))
```

每个操作生成一个工具，输入 Schema 由声明的参数类型推导。参数在进入处理函数前、结果在返回后都由 Keel 校验；错误以 JSON 文本返回 `code`、`message` 和 `data` 并置 `isError`，agent 看到的错误契约与 CLI 调用方一致。`#:allowed?` 用于筛选本次会话开放哪些操作，授权判断仍由应用负责。

客户端、HTTP 传输、取消操作、资源和提示词不属于当前实现范围。

[API 说明](docs/api.md) · [实施任务](https://github.com/turlamai-labs/mcp-stdio/issues/1)

MIT，详见 LICENSE。
