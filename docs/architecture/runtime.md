# 运行时：协议、回合与 Agent

## 本机协议

- **传输**：`/tmp/loom-<uid>/<sha256(资料目录)前 16 字节>.sock`，目录权限 0700。帧为 JSON-RPC 2.0，单帧上限 16 MiB。实现见 [DaemonWire.swift](../../src/Core/LoomCore/DaemonWire.swift)（客户端 `LocalSocket`、`DaemonClient`）与 [DaemonHost.swift](../../src/Core/LoomCore/DaemonHost.swift)（服务端）。
- **握手**：每个连接先发 `hello {major:"1", frameLimit}`；服务端返回主版本、资料目录、协商后的帧上限和能力列表。资料目录不一致或缺少所需能力（`terminal.*` 需要 `terminal`，`acp.*` 需要 `acp`，`conversation.status` 和 `conversation.read` 需要 `attention`）时客户端报错，并提示重启旧版 `loomd`。
- **一连接一请求**：握手后只处理一个请求，慢读者只占用自己的 socket 线程。订阅使用持久游标加有界长轮询（`run.subscribe {id, afterSeq}` 返回一页事件）。
- **幂等**：写操作带 `request` 编号。`loomd` 在 `receipts` 表中按方法与编号记录参数签名（SHA-256）和结果；同编号同参数的重试取回原结果，参数不同则拒绝。`run.start` 的回执在回合被受理时写入，客户端断线重试不会重复启动 Agent。
- **关注状态**：`conversation.status {kind?}` 为每个会话给出一个关注状态，优先级为 `approval`（有待答审批）> `failed`（最近回合失败、超时或中断且未读）> `running` > `unread`（最近回合完成且未读）> `idle`，见 [Attention.swift](../../src/Core/LoomCore/Attention.swift)。查询时顺带回收无人持有的运行中回合。`conversation.read {id, turn}` 记录已读位置：运行中的回合不记录，位置只前进不后退。它天然幂等，因此不带 `request`、不写 `receipts`。
- **环境**：请求可附带客户端的 `LaunchEnvironment` 快照（登录 shell 环境）。服务端只用于本次调用，不落盘。

### 方法一览

| 分组 | 方法 |
| --- | --- |
| 会话与回合 | `project.list` `project.add` `conversation.list` `conversation.get` `conversation.new` `conversation.status` `conversation.read` `research.new` `turn.list` `turn.logs` `revision` |
| 运行 | `run.start` `run.subscribe` `run.stop` |
| 审批 | `permit.list` `permit.answer` |
| Research | `research.citations` `research.source` |
| Agent 设置 | `agent.list` `agent.save` `agent.doctor` `agent.testModel` `agent.models` `acp.discover` `acp.register` `acp.models` `acp.backend` |
| 终端 | `terminal.new` `terminal.list` `terminal.attach` `terminal.detach` `terminal.read` `terminal.input` `terminal.resize` `terminal.stop` `terminal.hook.get` `terminal.hook.set` `terminal.hook.report` |
| 诊断 | `runtime.info` |

## 一次回合

```mermaid
sequenceDiagram
  participant C as App / CLI
  participant H as loomd (DaemonHost)
  participant S as Store.send
  participant A as AgentCall
  participant P as Agent 子进程
  C->>H: run.start {conversation, question, request, access, timeout}
  H->>H: 查 receipts；登记 Cancellation
  H->>S: 工作线程执行
  S->>S: 取 SQLite 回合租约，写 started
  H-->>C: 返回 run ID（受理即返回）
  S->>A: execute(session)
  A->>P: stdio JSON / ACP / PTY
  P-->>A: 流式输出、工具调用、审批请求
  A->>S: publish(Update) → events 表
  C->>H: run.subscribe {id, afterSeq}
  H-->>C: 已提交事件页
  S->>S: 写终态（done / failed / cancelled / timeout / interrupted）
```

- [Service.swift](../../src/Core/LoomCore/Service.swift) 的 `Store.send` 校验输入、获取回合租约、组装 `AgentCall`，并在结束时写终态。`loomd` 异常退出后，下次读取会把遗留的运行中回合标为 interrupted（`recoverIfAbandoned`）。
- 超时由 `run.start` 的 `timeout` 指定，范围 1–1200 秒，默认 300。`run.stop` 触发 `Cancellation`，进程树由 `loom_supervise` 回收。
- [Transport.swift](../../src/Core/LoomCore/Transport.swift) 的工作线程独占子进程管道，用 `poll` 保证静默时也能响应取消；[PipeInbox.swift](../../src/Core/LoomCore/PipeInbox.swift) 并发排空 stdout / stderr，只对 stdout 施加背压。stderr 只记录分类，不保存原文（可能含凭据或提示词）。

## Agent 适配器

[Adapters.swift](../../src/Core/LoomCore/Adapters.swift) 按 `Agent` 分派：

| Agent | 调用方式 | 进程复用 |
| --- | --- | --- |
| Codex | `codex app-server --listen stdio://`，关闭 hooks、plugins 等；JSON-RPC `thread/start`、`thread/resume` | 是 |
| Claude Code | `claude -p --input-format stream-json --output-format stream-json`，审批走 `--permission-prompt-tool stdio` | 是 |
| OpenCode | 默认 ACP v1（[OpenCode.swift](../../src/Core/LoomCore/OpenCode.swift) 生成私有配置），可切回 `opencode run --format json` | 每回合独立进程 |
| 通用 ACP | [ACP.swift](../../src/Core/LoomCore/ACP.swift) 的 `ACPPeer`；启动器由 [ACPRegistry.swift](../../src/Core/LoomCore/ACPRegistry.swift) 发现并登记 | 兼容回合间复用 |

[Runtime.swift](../../src/Core/LoomCore/Runtime.swift) 的 `AgentRuntime` 按配置（程序、工作目录、权限、模型来源）缓存空闲会话，空闲 300 秒或超过 12 个时回收；配置变化则重新建进程。

可执行文件的发现、启用状态与模型在 [AgentSettings.swift](../../src/Core/LoomCore/AgentSettings.swift)；登录 shell 环境的读取与过滤在 [ShellEnvironment.swift](../../src/Core/LoomCore/ShellEnvironment.swift)。

## 权限与审批

- [AccessMode.swift](../../src/Core/LoomCore/AccessMode.swift)：`read`（Research、诊断，内部使用）、`ask`、`auto`、`full`。各 Agent 的参数映射见 [2026-12-10 三档权限计划](../plans/2026-12-10/06:56-permission-modes-terminal-polish.md)。
- [Permissions.swift](../../src/Core/LoomCore/Permissions.swift)：`PermissionBroker` 只存在于持有回合的 `loomd`。Agent 发来的审批请求成为不可变的 `PermissionRequest`，客户端用 `permit.list` 读取、`permit.answer` 作答，首个有效答复生效。没有审批客户端在线且未要求等待时直接拒绝。
- Research 一律只读；引用由 [Research.swift](../../src/Core/LoomCore/Research.swift) 在打开时按目录句柄逐级解析，并校验行范围与内容指纹，防止符号链接逃逸出项目。

## 原生终端

[NativeTerminals.swift](../../src/Core/LoomCore/NativeTerminals.swift) 与 [TerminalSession.swift](../../src/Core/LoomCore/TerminalSession.swift)：`loomd` 持有 PTY 并在服务端运行 SwiftTerm，保证窗口断开时 TUI 仍能收到终端设备应答。同一时刻只有一个窗口持有输入。输入与滚屏只存在于内存；受理回执写入数据库，避免重连时启动第二个 TUI。支持 OSC 7501 的程序可报告工作、空闲或等待状态；Claude Code 的状态钩子通过启动参数注入，不修改用户设置文件。
