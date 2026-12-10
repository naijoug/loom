# Morph Code

[anymorph-ai/morph-code](https://github.com/anymorph-ai/morph-code) @ [`6d2d60c`](https://github.com/anymorph-ai/morph-code/tree/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659)（2026-12-10）· 4.1k ★ · SwiftUI + AppKit（macOS 15+）客户端，纯 Go 本机 daemon · MIT

## 定位

与 Loom 架构最接近的项目：原生 macOS SwiftUI App + 本机后台服务 + 独立 CLI。daemon 既能驱动本机官方 CLI（Antigravity `agy` 走 ACP、Claude Code、Codex app-server），也内置一个 Go 编写的 Agent 循环，可直接用 API key。

## 架构

- **分层**：`apple/Packages/MorphCore`（Swift 6：SQLite + FTS5、模型、同步）、`apple/Apps/Shared`（SwiftUI 工作区、侧栏、检查器、终端、网页预览）、`apple/Apps/MorphMac`（入口、MenuBarExtra、daemon 生命周期）；`morphcode/` 是 Go CLI 与 daemon，`127.0.0.1:4415` 上提供 HTTP + SSE 的 `/v1/code/*` API。[README#Architecture](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/README.md#architecture)
- **Claude 适配**：`claude -p --output-format stream-json --verbose --permission-mode …`；需要审批或提问时改用双向 stream-json（`--input-format stream-json --permission-prompt-tool stdio`），审批以 `control_request` / `control_response` 往返；续聊 `--resume`，分叉 `--resume X --fork-session`。[claude_adapter.go#L20-L40](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/harness/claude_adapter.go#L20-L40) · [#L298-L309](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/harness/claude_adapter.go#L298-L309)
- **每回合 git 检查点**：快照是 git tree，存在 daemon 数据目录下的私有对象库；通过 `GIT_INDEX_FILE`、`GIT_OBJECT_DIRECTORY` 和 alternates 读取用户仓库，不写用户仓库的 index、objects 和 refs。未跟踪的大文件、文件过多的目录、依赖缓存目录排除；每个工作区只保留最近 N 个回合。[checkpoint.go](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/checkpoint/checkpoint.go)
- **daemon 重启接续**：优雅退出时暂停所有回合并等待落盘；新 daemon 启动后用「完成被中断的请求、不要重做已完成部分」的提示自动续跑，崩溃导致的续跑有次数上限，防止崩溃循环。[restart.go](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/server/restart.go)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 多线程 + worktree 并行 | 多仓库、多 worktree 同时运行独立线程 | 可借鉴 |
| 追问排队 | 回合进行中输入的消息进入队列托盘，依次发送 | 可借鉴 |
| 回合中引导（steer） | `POST /threads/{id}/steer`，消息经 stdin 送进运行中的 Claude 回合 | 可借鉴 |
| 侧聊（Side Chat） | 从父线程会话分叉出只读子线程提问，不影响父线程；可转为独立线程 | 可借鉴，设计成熟 |
| 线程分叉 | 原生 fork（Claude `--fork-session`、Codex、agy） | 可借鉴 |
| 每回合检查点与回退 | 列出回合改动的文件，一键还原 | 可借鉴，推荐此实现 |
| 自动压缩上下文 | 长对话自动 compact | 不适用（交给各 CLI） |
| 审批卡片 + 规则 | 行内审批、命令前缀白名单、Allow/Ask/Deny 规则、Plan / Default / Full Access 三档 | 部分已有（三档审批）；白名单与规则可借鉴 |
| 生命周期 hooks | PreToolUse、PostToolUse、Notification、Stop | 可借鉴 |
| Git 面板 | 行内 hunk diff、暂存/撤销 hunk、提交、分支、worktree、`gh` PR 检查与日志 | 可借鉴 |
| PR 监视 | 跟踪 PR 检查状态 | 可借鉴（低优先级） |
| 网页预览 | 内置 WKWebView：视口切换、元素拾取、截图到输入框、Console/Network | 不适用于当前范围 |
| PTY 终端 | 每个项目或 worktree 的交互 shell，可分屏 | 已有（终端页） |
| 定时运行 | RRULE 定时任务 | 可借鉴（低优先级） |
| CLI 会话导入 | 导入本机 Claude Code / Codex 会话（⌘⇧I） | 可借鉴 |
| 命令面板 | 全局命令面板 | 可借鉴 |
| 菜单栏 | MenuBarExtra 显示状态 | 可借鉴 |
| 归档 | 线程归档视图 | 可借鉴 |
| 语音听写 | 输入框语音 | 不适用 |
| 内置 Agent 与自定义 provider | API key、OpenAI/Anthropic 兼容端点 | 不适用：Loom 只编排本机 Agent |

## 值得参考的实现

- **检查点**是 Loom 实现「回退本回合改动」的最佳对照：不碰用户仓库状态、有大小与数量上限、按回合保留。
- **Claude 双模式**：不需要审批的回合用单向流，需要时切换到 `--permission-prompt-tool stdio`。Loom 的 Claude 适配可对照其 `control_request` 处理。
- **侧聊的边界**：只读、带上父回合的有限进度（步数和字符数上限）、不回写父线程。[side_chat.go](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/server/side_chat.go)
- **重启自动续跑**与 Loom 当前「标为 interrupted」不同；可作为可选行为，但要有次数上限和明确提示。

## 不宜照搬

- 本机 HTTP 端口加 token，Loom 用用户私有 Unix socket 更收敛。
- SwiftUI 文件单个超过 150 KB（如 `MorphCodeInspectorView.swift`），不适合作为代码组织参考。
